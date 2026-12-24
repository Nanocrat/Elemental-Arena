shader_type spatial;
// Drawn arcs on a flat card: shock rings, crescent slashes and brush strokes. The outer edge is
// exactly `reach` x half the card, so a card two radii wide draws a hitbox of that radius.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/vfx/vfx_common.gdshaderinc"
#include "res://shaders/vfx/vfx_paint_common.gdshaderinc"

// assets/vfx/paint/tiles.png: R long streaks, G filaments, B clouds, A grain.
uniform sampler2D tiles : repeat_enable, filter_linear_mipmap;
uniform float reach = 1.0;
// Radial thickness at the middle of the arc (fraction of the radius).
uniform float thickness = 0.3;
// Total sweep in turns (1 = a closed ring); arcs taper to points at both ends.
uniform float sweep = 1.0;
// The bright head runs along the arc over this part of the life; the tail then follows (0 = whole at once).
uniform float draw_time : hint_range(0.0, 1.0) = 0.0;
// Rings: the radius grows from `start_reach` to `reach` over this part of the life.
uniform float grow_time : hint_range(0.0, 1.0) = 0.0;
uniform float start_reach = 0.3;
uniform float torn = 0.45;
uniform vec2 tile = vec2(3.0, 1.0);
uniform float flow = 0.6;
// Uneven outer edge (0 keeps it a true circle, as hitbox rings must be).
uniform float wobble = 0.0;
uniform bool is_particle = false;
uniform bool looping = false;

varying flat float v_age;
varying flat float v_erode;

void vertex() {
	v_age = is_particle ? INSTANCE_CUSTOM.y : age;
	v_erode = is_particle ? 1.0 - COLOR.a : instance_erosion;
	vfx_billboard(MODELVIEW_MATRIX, MODEL_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// 0 at the front (-Y in UV = forward), running clockwise.
	float turn = atan(p.x, -p.y) / TAU;
	float along = turn / max(sweep, 0.001) + 0.5;      // 0..1 across the arc
	float outer = reach;
	if (grow_time > 0.0) {
		float g = clamp(v_age / grow_time, 0.0, 1.0);
		outer = mix(start_reach, reach, 1.0 - pow(1.0 - g, 3.0));
	}
	float body = 1.0;
	if (sweep < 0.999) {
		float head = draw_time > 0.0 ? clamp(v_age / draw_time, 0.0, 1.0) * 1.04 : 1.04;
		float tail = smoothstep(draw_time * 0.55, 1.0, v_age) * 0.92 * step(0.001, draw_time);
		float s = clamp((along - tail) / max(head - tail, 0.001), 0.0, 1.0);
		// Thin at the tail, fullest near the head, a sharp point at both ends.
		body = pow(s, 0.75) * sqrt(clamp((1.0 - s) * 6.0, 0.0, 1.0)) * step(tail, along) * step(along, head);
	}
	float slide = (looping ? TIME : v_age) * flow;
	vec2 st = vec2(turn * tile.x - slide, r * tile.y * 1.4);
	vec4 t = texture(tiles, st);
	float grain = texture(tiles, st * vec2(2.0, 1.7) + 0.37).a;
	outer *= 1.0 - wobble * texture(tiles, vec2(turn * 2.0 + slide * 0.15, slide * 0.1)).b;
	float width = thickness * outer * body;
	float inside = (outer - r) / max(width, 0.0001);    // 0 at the outer edge, 1 at the inner
	// Crisp outer edge, torn inner edge.
	float ragged = (t.r - 0.5) * 2.2 * torn + (grain - 0.5) * 0.5 * torn;
	float inner = (1.0 - inside + ragged * smoothstep(0.05, 0.6, inside)) * 0.5 + 0.5 - 0.25 * inside;
	float rim = clamp(0.5 + (outer - r) * 14.0, 0.0, 1.0);
	float field = min(rim, clamp(inner, 0.0, 1.0)) * step(0.004, width);
	float heat = clamp(0.98 - inside * 0.85 + (t.g - 0.45) * 0.35, 0.0, 1.0);
	float glow = exp(-abs(r - outer) * 14.0) * body * smoothstep(1.0, 0.9, r);
	// Anything sweeping past the lens thins out instead of filling the screen.
	float fade = smoothstep(0.5, 2.2, -VERTEX.z) * vfx_soft_fade(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
	float order = t.b * 0.7 + t.r * 0.3;
	fade *= 1.0 - clear_view_open(VERTEX, VIEW_MATRIX, order) * 0.8;
	vec4 c = vfx_paint(field, heat, order, glow, v_erode, intensity, fade);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
