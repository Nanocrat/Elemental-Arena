shader_type canvas_item;
// Torn edges closing in on the screen while an ultimate runs (GameFeel.ultimate_screen).
uniform sampler2D tiles : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.05, 1.0);
uniform float glow = 0.5;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = pow(pow(abs(p.x), 3.0) + pow(abs(p.y), 3.0), 1.0 / 3.0);
	float turn = atan(p.y, p.x) / TAU;
	float streak = texture(tiles, vec2(r * 0.45 - TIME * 0.22, turn * 5.0)).r;
	float cloud = texture(tiles, UV * vec2(1.6, 0.9) + vec2(TIME * 0.03, 0.0)).b;
	float inner = mix(1.45, 1.10, amount);
	float field = r - inner + (streak - 0.5) * 0.42 + (cloud - 0.5) * 0.25;
	float cover = smoothstep(0.0, 0.03, field);
	float haze = smoothstep(-0.25, 0.1, field) * 0.25;
	vec3 hot = mix(tint.rgb, vec3(1.0, 0.9, 0.7), smoothstep(0.02, 0.25, field) * glow * 0.35);
	COLOR = vec4(mix(tint.rgb * 0.7, hot, cover), max(cover * mix(0.88, 0.5, glow), haze) * amount);
}
