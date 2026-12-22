shader_type spatial;
// A painted sheet (assets/vfx/paint, baked by tools/vfx/bake_sheets.py: R shape, G heat,
// B dissolve order, A halo) on a card, or wrapped round a tube, cone or ring wall.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/vfx/vfx_common.gdshaderinc"
#include "res://shaders/vfx/vfx_paint_common.gdshaderinc"

uniform sampler2D sheet : repeat_disable, filter_linear_mipmap;
uniform vec2 grid = vec2(8.0, 4.0);
// Frames a second for loops; one-shots play the sheet once over their life.
uniform float fps = 20.0;
uniform bool looping = true;
// 0 card, 1 wrapped (u along the mesh = up the sheet, v around = across it), 2 a drawn sliver
// (embers, glints: no sheet), 3 ribbon (u along the mesh = across the sheet).
uniform int mapping : hint_range(0, 3) = 0;
uniform float repeat_around = 1.0;
// Wrapped shapes also slide along (sheet heights per second) and fade at their open end.
uniform float near_clear : hint_range(0.0, 1.0) = 0.0;
uniform float end_fade = 0.0;
// Beam mode: the card turns round the effect's flow axis (-Z) to face the camera.
uniform bool along_flow = false;
uniform bool is_particle = false;
// Fully drawn from this many metres in front of the camera.
uniform float lens_clear = 2.2;
// Slivers: 1 = a leaf (embers, drops); lower = a thin line (wind, sparks).
uniform float sliver_width : hint_range(0.05, 1.0) = 1.0;
// Camera-facing bursts inside a body are drawn this many metres nearer the camera.
uniform float pull = 0.0;

varying flat float v_frame;
varying flat float v_erode;
varying flat float v_flip;

void vertex() {
	float frames = grid.x * grid.y;
	if (is_particle) {
		float own = INSTANCE_CUSTOM.z;
		v_frame = looping ? floor(mod(TIME * fps + own * frames, frames)) : floor(min(INSTANCE_CUSTOM.y, 0.999) * frames);
		v_erode = 1.0 - COLOR.a;
		v_flip = step(0.5, fract(own * 7.31));
	} else {
		v_frame = looping ? floor(mod(TIME * fps + floor(seed * frames), frames)) : floor(min(age, 0.999) * frames);
		v_erode = instance_erosion;
		v_flip = mapping == 0 && !along_flow ? step(0.5, seed) : 0.0;
	}
	if (along_flow) {
		vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec3 axis = -normalize(MODEL_MATRIX[2].xyz);
		vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
		vec3 side = normalize(cross(to_cam, axis) + vec3(0.0001, 0.0, 0.0));
		mat4 m = mat4(vec4(axis * scale.z, 0.0), vec4(side * scale.x, 0.0), vec4(cross(axis, side), 0.0), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
	} else if (billboard_mode == 1 && is_particle) {
		// Camera-facing with the particle's own turn.
		float size = length(MODEL_MATRIX[0].xyz);
		float c = cos(INSTANCE_CUSTOM.x);
		float s = sin(INSTANCE_CUSTOM.x);
		mat4 m = mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
		VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
	} else {
		if (billboard_mode == 1) {
			float c = cos(roll);
			float s = sin(roll);
			VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy;
		}
		vfx_billboard(MODELVIEW_MATRIX, MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX);
		MODELVIEW_MATRIX[3].xyz *= 1.0 - clamp(pull / max(length(MODELVIEW_MATRIX[3].xyz), 0.01), 0.0, 0.6);
	}
}

void fragment() {
	vec2 uv = UV;
	// Anything sweeping past the lens thins out instead of filling the screen.
	float lens = smoothstep(0.5, lens_clear, -VERTEX.z);
	float fade = lens;
	if (mapping == 2) {
		// A thin leaf, fatter toward its head, with a hot middle.
		vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
		float half_width = 0.22 * sliver_width * pow(q.y, 0.8) * sqrt(max(1.0 - q.y, 0.0)) * 2.2;
		float leaf = 1.0 - abs(q.x) / max(half_width, 0.001);
		float open = clear_view_open(VERTEX, VIEW_MATRIX, 0.5);
		vec4 s = vfx_paint(clamp(0.5 + leaf * 0.6, 0.0, 1.0), clamp(0.45 + leaf * 0.6 - v_erode * 0.4, 0.0, 1.0), 0.5,
				exp(-abs(q.x) * 5.0) * smoothstep(0.0, 0.3, q.y) * smoothstep(1.0, 0.7, q.y), v_erode,
				intensity, lens * (1.0 - open) * vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX));
		ALBEDO = s.rgb;
		ALPHA = s.a;
	} else {
	vec2 cell = 1.0 / grid;
	vec2 dx;
	vec2 dy;
	if (mapping == 1) {
		vec2 wrapped = vec2(UV.y * repeat_around, 1.0 - UV.x);
		dx = dFdx(wrapped) * cell;
		dy = dFdy(wrapped) * cell;
		uv = vec2(fract(wrapped.x), clamp(wrapped.y, 0.004, 0.996));
		fade *= 1.0 - smoothstep(1.0 - end_fade, 1.0, UV.x) * step(0.001, end_fade);
		// Seen from outside, the near side of a big wall thins above its foot, so the fight shows.
		if (FRONT_FACING) {
			fade *= 1.0 - near_clear * smoothstep(0.12, 0.42, UV.x);
		}
	} else if (mapping == 3) {
		vec2 wrapped = vec2(UV.x * repeat_around, UV.y);
		dx = dFdx(wrapped) * cell;
		dy = dFdy(wrapped) * cell;
		uv = vec2(fract(wrapped.x), wrapped.y);
		fade *= smoothstep(0.0, max(end_fade, 0.001), UV.x) * smoothstep(1.0, 1.0 - max(end_fade, 0.001), UV.x);
	} else {
		uv.x = mix(uv.x, 1.0 - uv.x, v_flip);
		dx = dFdx(uv) * cell;
		dy = dFdy(uv) * cell;
	}
	vec2 at = (vec2(mod(v_frame, grid.x), floor(v_frame / grid.x)) + clamp(uv, 0.002, 0.998)) * cell;
	vec4 p = textureGrad(sheet, at, dx, dy);
	fade *= vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
	// Torn open rather than faded, so what is left of the flames stays crisp.
	float open = clear_view_open(VERTEX, VIEW_MATRIX, p.b);
	vec4 c = vfx_paint(p.r, p.g, p.b, p.a, max(v_erode, open * 0.8), intensity, fade * (1.0 - open * 0.75));
	ALBEDO = c.rgb;
	ALPHA = c.a;
	}
}
