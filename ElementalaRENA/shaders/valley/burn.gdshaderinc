// The valley's burn map (VerdantArt): x = burnt, y = glowing, with ragged brushy borders.
uniform sampler2D burn_map : filter_linear, repeat_disable, hint_default_black;
vec2 burnt(vec2 at) {
	vec2 fire = textureLod(burn_map, at / (1.6 * 64.0) + 0.5, 0.0).rg;
	float rag = textureLod(valley_noise, at * 0.23, 0.0).b - 0.5;
	return vec2(smoothstep(0.3, 0.6, fire.r + rag * 0.5), fire.g * smoothstep(0.1, 0.5, fire.g + rag * 0.6));
}
