shader_type canvas_item;
// The world turned into an ink painting (GameFeel.ink_world): greys become washes of ink on paper,
// outlines darken, and anything strongly coloured (the elements' effects) keeps its colour.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D tiles : repeat_enable, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
// 0: the whole picture. 1: only toward the edges of the screen.
uniform float edges : hint_range(0.0, 1.0) = 0.0;
uniform vec3 paper : source_color = vec3(0.985, 0.98, 0.955);
uniform vec3 ink : source_color = vec3(0.08, 0.09, 0.10);

float grey(vec2 uv) {
	return dot(textureLod(screen, uv, 0.0).rgb, vec3(0.3, 0.55, 0.15));
}

void fragment() {
	vec3 seen = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float cloud = texture(tiles, SCREEN_UV * vec2(1.7, 1.0)).b;
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	float out_from_middle = smoothstep(0.35, 1.25, length(p) + (cloud - 0.5) * 0.35);
	float here = amount * mix(1.0, out_from_middle, edges);
	vec2 px = SCREEN_PIXEL_SIZE * 1.6;
	float tone = grey(SCREEN_UV);
	float line = abs(grey(SCREEN_UV + vec2(px.x, 0.0)) - grey(SCREEN_UV - vec2(px.x, 0.0)))
			+ abs(grey(SCREEN_UV + vec2(0.0, px.y)) - grey(SCREEN_UV - vec2(0.0, px.y)));
	// Three washes with soft, uneven borders.
	float wet = tone + (cloud - 0.5) * 0.12;
	float wash = 0.16 + 0.34 * smoothstep(0.14, 0.2, wet) + 0.3 * smoothstep(0.32, 0.4, wet) + 0.2 * smoothstep(0.52, 0.62, wet);
	wash -= smoothstep(0.1, 0.35, line) * 0.55;
	vec3 painted = mix(ink, paper, clamp(wash, 0.0, 1.0));
	float high = max(seen.r, max(seen.g, seen.b));
	float low = min(seen.r, min(seen.g, seen.b));
	float vivid = smoothstep(0.42, 0.72, (high - low) / max(high, 0.05)) * smoothstep(0.45, 0.8, high);
	COLOR = vec4(mix(seen, mix(painted, seen, vivid), here), 1.0);
}
