// Small silver fish seen through the ice: flat shapes just over its surface, dim enough to look as if they swam under
// it. Each circles its school's middle by itself (custom data: x = phase, y = radius, z = speed, w = size).
// `fright` 0-1 throws the school apart and fades it, just before the whale comes.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float fright : hint_range(0.0, 1.0) = 0.0;
varying float seen;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * TAU;
	float pace = TIME * INSTANCE_CUSTOM.z;
	float reach = INSTANCE_CUSTOM.y * (1.0 + 0.25 * sin(pace * 0.7 + phase * 3.0)) + fright * fright * 9.0;
	float turn = phase * 0.35 + pace;
	vec2 at = vec2(cos(turn), sin(turn) * 0.7) * reach + 1.4 * vec2(sin(TIME * 0.13), cos(TIME * 0.17));
	vec2 way = normalize(mix(vec2(-sin(turn), cos(turn) * 0.7), vec2(cos(turn), sin(turn)), smoothstep(0.02, 0.2, fright)));
	float back = clamp((VERTEX.z + 0.15) / 0.3, 0.0, 1.0);
	vec2 body = VERTEX.xz * INSTANCE_CUSTOM.w;
	body.x += sin(TIME * mix(9.0, 24.0, fright) + phase * 5.0 - back * 3.0) * 0.045 * back;
	VERTEX = vec3(at.x + body.x * way.y - body.y * way.x, 0.0, at.y - body.x * way.x - body.y * way.y);
	float glint = 0.75 + 0.5 * max(sin(TIME * 1.3 + phase * 7.0), 0.0);
	seen = (1.0 - smoothstep(0.45, 1.0, fright)) * glint * (1.0 - smoothstep(16.0, 30.0, distance(CAMERA_POSITION_WORLD, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz)));
}

void fragment() {
	ALBEDO = COLOR.rgb * vec3(0.55, 0.68, 0.76);
	ALPHA = 0.60 * seen;
}
