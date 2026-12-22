// The fall: long falling strands, torn at the sides, breaking into white at the lip and the foot.
// UV x across, UV y metres from the top.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 water : source_color = vec3(0.40, 0.72, 0.80);
uniform vec3 shade : source_color = vec3(0.22, 0.52, 0.64);
uniform vec3 foam : source_color = vec3(0.96, 1.0, 0.99);
uniform float drop = 17.0;
uniform float roar = 0.0;     // 0-1: swollen before and during a flash flood

void vertex() {
	VERTEX += NORMAL * (sin(UV.y * 1.3 - TIME * 5.0 + UV.x * 9.0) * (0.07 + 0.16 * roar) + 0.35 * roar);
}

void fragment() {
	float t = UV.y / drop;
	float fall = TIME * 0.62;
	float broad = texture(valley_noise, vec2(UV.x * 0.9, UV.y * 0.022 - fall * 0.42)).g;
	float strand = texture(valley_noise, vec2(UV.x * 2.4 + 0.2, UV.y * 0.035 - fall * 0.75)).b;
	float strands = strand * 0.6 + broad * 0.4;
	vec3 colour = mix(shade, water, smoothstep(0.32, 0.46, strands));
	colour = mix(colour, foam, smoothstep(0.52 - 0.12 * t - 0.12 * roar, 0.58 - 0.1 * t - 0.1 * roar, strands));
	colour = mix(colour, foam, smoothstep(0.80, 0.98, t + (strand - 0.5) * 0.25) + (1.0 - smoothstep(0.0, 0.07, t)) * 0.6);
	float side = abs(UV.x * 2.0 - 1.0);
	float torn = texture(valley_noise, vec2(UV.x * 1.3, UV.y * 0.012 - fall * 0.5)).g;
	ALPHA = 1.0 - smoothstep(0.72 + 0.2 * roar, 0.98 + 0.2 * roar, side + (torn - 0.5) * 0.35);
	ALBEDO = colour;
}
