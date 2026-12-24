shader_type canvas_item;
// A fighter's splash on paper (SplashArt): an ink outline with a rim of paper round it. They
// arrive as a shape of ink that rises from the feet, then the colour runs in. They breathe.
// The texture needs a transparent border at least 2.4 * `width` texels wide.

#include "ink_common.gdshaderinc"

uniform vec4 ink : source_color = vec4(0.08, 0.09, 0.10, 1.0);
uniform vec4 paper : source_color = vec4(0.985, 0.98, 0.966, 1.0);
uniform float width = 4.0;
uniform float rim = 1.0;
uniform float arrived = 1.0;
// 1 keeps them a silhouette.
uniform float silhouette = 0.0;
uniform float breath_px = 3.0;

void vertex() {
	float up = 1.0 - UV.y;
	VERTEX.y -= up * breath_px * (0.5 + 0.5 * sin(TIME * 1.7));
	VERTEX.x += up * up * breath_px * 0.7 * sin(TIME * 0.85);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	float line = 0.0;
	float edge = 0.0;
	for (int i = 0; i < 16; i++) {
		vec2 way = vec2(cos(float(i) * 0.3926991), sin(float(i) * 0.3926991)) * TEXTURE_PIXEL_SIZE * width;
		line = max(line, texture(TEXTURE, UV + way).a);
		edge = max(edge, texture(TEXTURE, UV + way * 2.2).a);
	}
	vec2 at = UV / TEXTURE_PIXEL_SIZE / (width * 9.0);
	float grain = noise(at) * 0.6 + noise(at * 4.0) * 0.4;
	float up = 1.0 - UV.y;
	float risen = smoothstep(-0.05, 0.05, arrived * 3.2 - up * 1.1 - grain * 0.5);
	float coloured = smoothstep(-0.10, 0.10, arrived * 2.4 - 0.85 - abs(up - 0.62) * 0.9 - grain * 0.55) * (1.0 - silhouette);
	vec3 body = mix(ink.rgb, base.rgb, base.a * coloured);
	float shape = max(base.a, line);
	vec3 rgb = mix(paper.rgb, body, shape);
	COLOR = vec4(rgb, max(shape, edge * rim) * risen * COLOR.a);
}
