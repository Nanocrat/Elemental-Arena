// Body of the erosion shader (included by vfx_erosion.gdshader (additive) and
// vfx_erosion_mix.gdshader (mix: soot, ink, dark underlays)).
//
// A mesh carrying two panning painted noises and an erosion mask: colour comes from the element
// ramp (dark edge -> white core), alpha erodes through the mask with a soft or hard edge and an
// optional emissive burn band, a fresnel term brightens rims, the vertex can wobble (pinned at
// UV.x = 0 so a tail stays attached to its head). On particles, COLOR.a drives extra erosion.
#include "res://shaders/vfx/vfx_common.gdshaderinc"

uniform sampler2D ramp : source_color, repeat_disable, filter_linear;
uniform sampler2D mask_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D flow_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D flow_b : repeat_enable, filter_linear_mipmap;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec2 mask_scale = vec2(1.0, 1.0);
uniform vec2 mask_speed = vec2(0.0, 0.0);
uniform vec2 flow_speed_a = vec2(0.0, -0.5);
uniform vec2 flow_speed_b = vec2(0.15, -1.1);
uniform float erosion : hint_range(0.0, 1.0) = 0.0;
uniform float edge_soft : hint_range(0.0, 0.5) = 0.04;
uniform float burn_width : hint_range(0.0, 0.5) = 0.0;
uniform vec4 burn_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float value_scale = 1.0;
uniform float value_bias = 0.0;
uniform float fresnel_power = 3.0;
uniform float fresnel_value = 0.0;
uniform float fresnel_alpha = 0.0;
// Fade along U (0 = head .. 1 = tail): alpha *= 1 - smoothstep(fade_u_start, 1, U).
uniform float fade_u_start : hint_range(0.0, 1.0) = 1.0;
// Fade the open edges along V (rings, ribbons): alpha *= smoothstep(0, fade_v, min(V, 1 - V)).
uniform float fade_v = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float emission_boost = 1.0;
uniform float wobble_amount = 0.0;
uniform float wobble_speed = 0.6;
uniform bool wobble_root_mask = false;
uniform bool particle_color_erosion = true;

varying float v_particle_erosion;
varying vec3 v_particle_tint;

void vertex() {
	if (wobble_amount > 0.0) {
		float n = texture(flow_a, UV * 0.5 + vec2(TIME * wobble_speed, TIME * wobble_speed * 0.7)).r - 0.5;
		float pin = wobble_root_mask ? smoothstep(0.0, 0.35, UV.x) : 1.0;
		VERTEX += NORMAL * n * wobble_amount * pin;
	}
	v_particle_erosion = particle_color_erosion ? 1.0 - COLOR.a : 0.0;
	v_particle_tint = COLOR.rgb;
	vfx_billboard(MODELVIEW_MATRIX, MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	float fa = texture(flow_a, uv + TIME * flow_speed_a).r;
	float fb = texture(flow_b, uv * 1.7 + vec2(0.37, 0.11) + TIME * flow_speed_b).r;
	float flow = fa * 0.55 + fb * 0.45;
	float mask = texture(mask_tex, UV * mask_scale + TIME * mask_speed).r;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), fresnel_power);
	float e = max(max(erosion, instance_erosion), v_particle_erosion);
	// Dissolve order: the painted mask, broken up by the flow so the holes move.
	float order = clamp(mask * 0.7 + flow * 0.3, 0.0, 1.0);
	float alpha = vfx_erode(order, e, edge_soft);
	float burn = 0.0;
	if (burn_width > 0.0 && e > 0.0) {
		burn = alpha - vfx_erode(order, e + burn_width, edge_soft);
	}
	alpha *= 1.0 - smoothstep(fade_u_start, 1.0, UV.x);
	if (fade_v > 0.0) {
		alpha *= smoothstep(0.0, fade_v, min(UV.y, 1.0 - UV.y));
	}
	alpha *= clamp(1.0 - fresnel_alpha + fres * fresnel_alpha, 0.0, 1.0);
	float value = clamp(flow * value_scale + value_bias + fres * fresnel_value, 0.0, 1.0);
	vec3 col = texture(ramp, vec2(value, 0.5)).rgb;
	col = mix(col, burn_color.rgb, clamp(burn * burn_color.a, 0.0, 1.0));
	ALBEDO = col * v_particle_tint * emission_boost * intensity;
	ALPHA = clamp(alpha * opacity * vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX), 0.0, 1.0);
}
