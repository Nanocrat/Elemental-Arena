// Shared by the Verdant Valley shaders: the game's two-tone cel light (as in toon.gdshader) plus
// drifting cloud shadows, wind and large-scale colour variation. Needs `varying vec3 world_position`.
uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 shade_tint : source_color = vec4(0.40, 0.50, 0.62, 1.0);
uniform float shade_softness = 0.1;
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.55;
uniform float back_light = 0.0;

varying vec3 world_position;

float cloud_cover(vec3 p) {
	float n = textureLod(valley_noise, p.xz * 0.0085 + TIME * vec2(0.0045, 0.0021), 0.0).g;
	return smoothstep(0.56, 0.68, n) * cloud_strength;
}

// Slow gusts rolling over the valley, -1..1 with a steady lean.
vec2 wind_at(vec3 p, float phase) {
	float gust = textureLod(valley_noise, p.xz * 0.018 - TIME * vec2(0.055, 0.03), 0.0).g;
	float flutter = sin(TIME * 2.6 + phase * 6.28 + p.x * 0.7 + p.z * 0.5);
	return vec2(0.86, 0.5) * ((gust - 0.35) * 1.5 + flutter * 0.16);
}

// Broad patches of drier and fresher green, so the meadow and its grass never look like one flat tile.
vec3 meadow_tint(vec3 p) {
	float n = textureLod(valley_noise, p.xz * 0.021 + 0.3, 0.0).g;
	float m = textureLod(valley_noise, p.xz * 0.067, 0.0).g;
	return mix(vec3(0.74, 0.90, 0.92), vec3(1.14, 0.99, 0.80), smoothstep(0.28, 0.72, n * 0.65 + m * 0.35));
}

void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(0.5 - shade_softness, 0.5 + shade_softness, facing);
	float reach = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		lit *= smoothstep(0.25, 0.65, ATTENUATION) * (1.0 - cloud_cover(world_position));
	} else {
		reach = ATTENUATION;
	}
	float strength = 0.66 + 0.34 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 fill = LIGHT_IS_DIRECTIONAL ? shade_tint.rgb * 0.38 * (1.0 - lit) : vec3(0.0);
	// Sun shining through leaves and blades seen against the light.
	float through = back_light * pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 3.0) * smoothstep(0.2, 0.7, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (vec3(lit * strength) + fill + through * vec3(0.9, 1.0, 0.35)) * reach;
}
