shader_type spatial;
// Heat haze / refraction / shockwave: offsets the screen behind the mesh by a panning noise,
// strongest at the mesh's rim-facing parts, fading out with erosion. Keep at most ~2 alive.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/vfx/vfx_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float strength = 0.015;
uniform vec2 noise_speed = vec2(0.0, -0.6);
uniform float erosion : hint_range(0.0, 1.0) = 0.0;
uniform float emission_boost = 1.0;

void vertex() {
	vfx_billboard(MODELVIEW_MATRIX, MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX);
}

void fragment() {
	float e = max(erosion, instance_erosion);
	float n = texture(noise_tex, UV * 2.0 + TIME * noise_speed).r - 0.5;
	float n2 = texture(noise_tex, UV * 3.1 + vec2(0.3, 0.7) - TIME * noise_speed * 0.6).r - 0.5;
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	vec2 offset = vec2(n, n2) * strength * (1.0 - e) * facing * intensity;
	ALBEDO = texture(screen_tex, SCREEN_UV + offset).rgb * emission_boost;
	ALPHA = (1.0 - e) * vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
}
