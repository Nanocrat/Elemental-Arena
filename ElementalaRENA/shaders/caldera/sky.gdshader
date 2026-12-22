// Dusk over the volcano: a dark smoky sky, an ember horizon and drifting smoke. The spire's plume is its own card.
shader_type sky;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.10, 0.10, 0.18);
uniform vec3 middle : source_color = vec3(0.32, 0.21, 0.28);
uniform vec3 horizon : source_color = vec3(0.86, 0.43, 0.26);
uniform vec3 smoke_lit : source_color = vec3(0.46, 0.30, 0.31);
uniform vec3 smoke_dark : source_color = vec3(0.13, 0.11, 0.16);

float cover(vec2 p) {
	return textureLod(valley_noise, p * 0.11, 0.0).g * 0.64 + textureLod(valley_noise, p * 0.31 + 0.4, 0.0).g * 0.26 + textureLod(valley_noise, p * 0.7, 0.0).b * 0.12;
}

void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 colour = mix(mix(horizon, middle, smoothstep(0.0, 0.28, h)), top, smoothstep(0.18, 0.8, h));
	float sun = clamp(dot(EYEDIR, LIGHT0_DIRECTION), 0.0, 1.0);
	colour += LIGHT0_COLOR * (pow(sun, 6.0) * 0.16 + pow(sun, 60.0) * 0.25);
	if (EYEDIR.y > 0.02) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.18) + TIME * vec2(0.004, 0.007);
		float c = cover(p);
		float shape = smoothstep(0.50, 0.55, c) * smoothstep(0.03, 0.18, EYEDIR.y);
		float lit = smoothstep(-0.03, 0.05, c - cover(p + normalize(LIGHT0_DIRECTION.xz + 0.001) * 0.16));
		colour = mix(colour, mix(smoke_dark, smoke_lit, lit), shape * 0.85);
	}
	COLOR = colour;
}
