// Body of the flipbook shader (included by vfx_flipbook.gdshader (additive) and
// vfx_flipbook_mix.gdshader (mix: ink, dark splats)).
#include "res://shaders/vfx/vfx_common.gdshaderinc"

uniform sampler2D sheet : repeat_disable, filter_linear_mipmap;
uniform sampler2D ramp : source_color, repeat_disable, filter_linear;
uniform ivec2 frames = ivec2(4, 4);
uniform bool held_frames = true;
// Loop at `fps` instead of playing once over the life (for looping licks and auras).
uniform bool loop = false;
uniform float fps = 20.0;
uniform bool use_particle_age = true;
uniform float erosion : hint_range(0.0, 1.0) = 0.0;
uniform float edge_soft : hint_range(0.0, 0.5) = 0.05;
uniform float value_scale = 1.0;
uniform float value_bias = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float emission_boost = 1.0;

varying float v_age;
varying float v_particle_erosion;
varying vec3 v_tint;
varying float v_phase;

void vertex() {
	v_age = use_particle_age ? INSTANCE_CUSTOM.y : age;
	v_phase = INSTANCE_CUSTOM.w;
	v_particle_erosion = 1.0 - COLOR.a;
	v_tint = COLOR.rgb;
	vfx_billboard(MODELVIEW_MATRIX, MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX);
}

vec4 frame_sample(float f, vec2 uv) {
	int total = frames.x * frames.y;
	int index = int(mod(f, float(total)));
	vec2 cell = vec2(float(index % frames.x), float(index / frames.x));
	return texture(sheet, (cell + uv) / vec2(frames));
}

void fragment() {
	int total = frames.x * frames.y;
	float f = loop ? (TIME + v_phase * 7.0) * fps : clamp(v_age, 0.0, 0.999) * float(total);
	vec4 s;
	if (held_frames) {
		s = frame_sample(floor(f), UV);
	} else {
		s = mix(frame_sample(floor(f), UV), frame_sample(floor(f) + 1.0, UV), fract(f));
	}
	float e = max(max(erosion, instance_erosion), v_particle_erosion);
	float alpha = s.a * vfx_erode(s.g, e, edge_soft);
	float value = clamp(s.r * value_scale + value_bias, 0.0, 1.0);
	ALBEDO = texture(ramp, vec2(value, 0.5)).rgb * v_tint * emission_boost * intensity;
	ALPHA = clamp(alpha * opacity * vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX), 0.0, 1.0);
}
