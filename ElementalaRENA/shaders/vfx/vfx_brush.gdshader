shader_type spatial;
// A brush stroke laid by a moving limb (InkTrail). UV.x runs from the old, drying tail (0) to the
// limb (1), UV.y across the stroke; COLOR.a is how much ink that point carries.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/vfx/vfx_paint_common.gdshaderinc"
instance uniform float instance_erosion = 0.0;
// 1 = a moving limb's stroke (InkTrail): only dressing, so it stays sheer, opens in front of fighters
// and thins out near the camera. 0 = a stroke that means something (paths, cables).
instance uniform float dressing = 0.0;

uniform sampler2D tiles : repeat_enable, filter_linear_mipmap;
// How lit the body of the stroke is (ink 0.05 is black; water and steel sit higher).
uniform float heat_base = 0.05;
// A card stretched between two points along the flow axis (cables, streaks) instead of a ribbon.
uniform bool straight = false;

void vertex() {
	if (straight) {
		vec3 axis = -normalize(MODEL_MATRIX[2].xyz);
		vec3 side = normalize(cross(normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz), axis) + vec3(0.0001, 0.0, 0.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(axis * length(MODEL_MATRIX[2].xyz), 0.0), vec4(side * length(MODEL_MATRIX[0].xyz), 0.0), vec4(cross(axis, side), 0.0), MODEL_MATRIX[3]);
		COLOR = vec4(1.0);
	}
}

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float bristle = texture(tiles, vec2(UV.x * 0.7, UV.y * 0.8)).r;
	float grain = texture(tiles, UV * vec2(1.5, 0.7)).a;
	float ink = COLOR.a;
	// Dry bristles split the tail; the head is solid and wet.
	float field = 0.5 + (ink - across) * 0.7 + (bristle - 0.62) * (1.3 - UV.x) * 1.5 + (grain - 0.5) * 0.2;
	field = min(field, 0.5 + ink * 1.5 - 0.12);
	float shine = smoothstep(0.24, 0.0, abs(UV.y - 0.3 - (bristle - 0.5) * 0.25)) * smoothstep(0.35, 0.9, UV.x);
	float heat = heat_base + shine * 0.5 + 0.40 * smoothstep(0.30, 0.0, field - 0.5) * step(0.5, field);
	float quiet = 1.0;
	if (dressing > 0.0) {
		float open = clear_view_open(VERTEX, VIEW_MATRIX, bristle);
		quiet = mix(1.0, 0.7 * (1.0 - open) * smoothstep(1.0, 4.5, -VERTEX.z), dressing);
	}
	vec4 c = vfx_paint(clamp(field, 0.0, 1.0), heat, 0.5, exp(-across * 2.5) * ink * 0.6, straight ? instance_erosion : 0.0, 1.0, quiet);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
