// Early dusk over the ice: amber round the low sun, blue above, long flat clouds, first stars, a green aurora high up.
shader_type sky;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 top : source_color = vec3(0.085, 0.125, 0.245);
uniform vec3 middle : source_color = vec3(0.25, 0.31, 0.45);
uniform vec3 horizon : source_color = vec3(0.50, 0.48, 0.56);
uniform vec3 amber : source_color = vec3(0.98, 0.60, 0.33);
uniform vec3 cloud_lit : source_color = vec3(0.82, 0.60, 0.52);
uniform vec3 cloud_dark : source_color = vec3(0.24, 0.28, 0.40);
uniform vec3 aurora : source_color = vec3(0.20, 0.80, 0.42);
uniform float aurora_strength = 0.45;

float cover(vec2 p) {
	return textureLod(valley_noise, p * vec2(0.07, 0.17), 0.0).g * 0.66 + textureLod(valley_noise, p * vec2(0.19, 0.45) + 0.4, 0.0).g * 0.34;
}

void sky() {
	float h = clamp(EYEDIR.y, 0.0, 1.0);
	float toward = clamp(dot(normalize(EYEDIR.xz + 0.0001), normalize(LIGHT0_DIRECTION.xz + 0.0001)) * 0.5 + 0.5, 0.0, 1.0);
	vec3 low = mix(horizon, amber, pow(toward, 3.0) * 0.85);
	vec3 colour = mix(mix(low, middle, smoothstep(0.0, 0.26 + 0.34 * toward * toward, h)), top, smoothstep(0.18 + 0.25 * toward, 0.85, h));
	float sun = clamp(dot(EYEDIR, LIGHT0_DIRECTION), 0.0, 1.0);
	colour += LIGHT0_COLOR * (pow(sun, 8.0) * 0.14 + pow(sun, 120.0) * 0.30);
	colour = mix(colour, vec3(1.5, 0.92, 0.48), smoothstep(0.9986, 0.9991, sun));
	vec2 cell = EYEDIR.xz / (abs(EYEDIR.y) + 0.35) * 46.0;
	float star = fract(sin(dot(floor(cell), vec2(12.9, 78.2))) * 43758.5);
	colour += vec3(0.7, 0.75, 0.85) * step(0.985, star) * smoothstep(0.35, 0.1, length(fract(cell) - 0.5)) * smoothstep(0.35, 0.7, h) * 0.6;
	if (EYEDIR.y > 0.02) {
		// Curtains: a wandering line across the sky, bright at its foot and combed upward.
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.30);
		float wave = textureLod(valley_noise, vec2(p.x * 0.13 + TIME * 0.003, 0.2), 0.0).g;
		float line = p.y + (wave - 0.5) * 2.6;
		float comb = 0.55 + 0.45 * textureLod(valley_noise, vec2(p.x * 0.9 + TIME * 0.008, 0.7), 0.0).b;
		float curtain = smoothstep(-0.05, 0.04, line) * exp(-max(line, 0.0) * 2.6) + 0.6 * smoothstep(-0.85, -0.76, line) * exp(-max(line + 0.8, 0.0) * 3.4);
		colour += aurora * curtain * comb * aurora_strength * smoothstep(0.28, 0.55, h) * (1.0 - smoothstep(0.35, 0.85, toward));
		vec2 q = EYEDIR.xz / (EYEDIR.y + 0.12) + TIME * vec2(0.006, 0.002);
		float c = cover(q);
		float shape = smoothstep(0.50, 0.56, c) * smoothstep(0.03, 0.14, EYEDIR.y) * (1.0 - smoothstep(0.30, 0.62, EYEDIR.y));
		float lit = smoothstep(-0.03, 0.05, c - cover(q + normalize(LIGHT0_DIRECTION.xz + 0.001) * 0.2));
		colour = mix(colour, mix(cloud_dark, mix(cloud_dark, cloud_lit, 0.35 + 0.65 * toward), lit), shape * 0.8);
	}
	COLOR = colour;
}
