shader_type spatial;
// Cel-shaded smoke (painted puff flipbook, 3 flat bands baked in R) drawn darkening over the scene:
// colour between `shadow_color` and `lit_color` by band, holes eaten through G as it erodes.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/vfx/vfx_common.gdshaderinc"

uniform sampler2D sheet : repeat_disable, filter_linear_mipmap;
uniform ivec2 frames = ivec2(4, 4);
uniform bool use_particle_age = true;
uniform vec4 shadow_color : source_color = vec4(0.16, 0.14, 0.15, 1.0);
uniform vec4 mid_color : source_color = vec4(0.36, 0.33, 0.33, 1.0);
uniform vec4 lit_color : source_color = vec4(0.62, 0.58, 0.55, 1.0);
uniform float erosion : hint_range(0.0, 1.0) = 0.0;
uniform float edge_soft : hint_range(0.0, 0.5) = 0.03;
uniform float opacity : hint_range(0.0, 1.0) = 0.9;
uniform float emission_boost = 1.0;

varying float v_age;
varying float v_particle_erosion;
varying vec3 v_tint;

void vertex() {
	v_age = use_particle_age ? INSTANCE_CUSTOM.y : age;
	v_particle_erosion = 1.0 - COLOR.a;
	v_tint = COLOR.rgb;
	vfx_billboard(MODELVIEW_MATRIX, MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX);
}

void fragment() {
	int total = frames.x * frames.y;
	int index = int(clamp(v_age, 0.0, 0.999) * float(total));
	vec2 cell = vec2(float(index % frames.x), float(index / frames.x));
	vec4 s = texture(sheet, (cell + UV) / vec2(frames));
	float e = max(max(erosion, instance_erosion), v_particle_erosion);
	float alpha = s.a * vfx_erode(s.g, e, edge_soft);
	vec3 col = s.r < 0.36 ? shadow_color.rgb : (s.r < 0.66 ? mid_color.rgb : lit_color.rgb);
	ALBEDO = col * v_tint * emission_boost * intensity;
	ALPHA = clamp(alpha * opacity * vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX), 0.0, 1.0);
}
