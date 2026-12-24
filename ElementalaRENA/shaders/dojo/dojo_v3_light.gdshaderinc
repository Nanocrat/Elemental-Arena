// Shared by the Grand Dojo v3 surfaces: the game's two-tone cel light (as in valley_light.gdshaderinc), with
// warm-edged pools of sun, glossy lamp and sun reflections on polished wood, and wind for hanging things.
// Needs `world_position` written in vertex(); `gloss` and `sharpness` in fragment() (0 = matt).
uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 shade_tint : source_color = vec4(0.46, 0.46, 0.58, 1.0);
uniform float shade_softness = 0.1;
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.35;

varying vec3 world_position;
varying float gloss;
varying float sharpness;

float cloud_cover(vec3 p) {
	float n = textureLod(valley_noise, p.xz * 0.0085 + TIME * vec2(0.0045, 0.0021), 0.0).g;
	return smoothstep(0.56, 0.68, n) * cloud_strength;
}

// How far something `hang` metres below its hook swings, in metres: slow gusts and its own rhythm.
vec3 swing(vec3 p, float hang, float phase, float strength) {
	float gust = 0.35 + 1.3 * smoothstep(0.35, 0.7, textureLod(valley_noise, p.xz * 0.012 - TIME * vec2(0.03, 0.017), 0.0).g);
	float beat = 0.95 + 0.5 * fract(phase * 7.3);      // one tempo for the whole piece, or it would shear apart over time
	return vec3(sin(TIME * beat + phase * 6.28), 0.0, 0.8 * sin(TIME * beat * 0.83 + phase * 17.0)) * hang * strength * gust;
}

void light() {
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(0.5 - shade_softness, 0.5 + shade_softness, facing);
	float reach = 1.0;
	vec3 tone = vec3(1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float sun = smoothstep(0.08, 0.88, ATTENUATION);
		lit *= sun * (1.0 - cloud_cover(world_position));
		tone = mix(vec3(1.0), vec3(1.12, 0.74, 0.42), sun * (1.0 - sun) * 2.6);      // the rim of a pool of sun glows
	} else {
		reach = ATTENUATION;
	}
	float strength = 0.66 + 0.34 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 fill = LIGHT_IS_DIRECTIONAL ? shade_tint.rgb * 0.38 * (1.0 - lit) : vec3(0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (vec3(lit * strength) * tone + fill) * reach;
	if (gloss > 0.0) {
		float shine = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT + vec3(0.0001))), 0.0, 1.0), sharpness);
		SPECULAR_LIGHT += LIGHT_COLOR * shine * gloss * lit * reach;
	}
}
