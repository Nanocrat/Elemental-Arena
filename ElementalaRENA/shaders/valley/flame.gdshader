// Burning grass: upright cards that always turn to the camera and loop the game's painted flame
// (assets/vfx/paint/flame.png, the same one Fire's abilities use). Instance custom data:
// x = phase, y = height in metres, z = strength.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;

#include "res://shaders/vfx/vfx_paint_common.gdshaderinc"

uniform sampler2D sheet : filter_linear_mipmap;
uniform vec2 grid = vec2(8.0, 4.0);

varying flat vec2 frame;
varying float strength_here;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(vec3(right.x, 0.0, right.z));
	float size = INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.z;
	float lean = 0.18 * sin(TIME * 2.3 + INSTANCE_CUSTOM.x * 20.0) + 0.12;
	vec3 at = foot + right * (VERTEX.x * size) + vec3(0.86, 0.0, 0.5) * lean * VERTEX.y * size + vec3(0.0, VERTEX.y * size, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float count = grid.x * grid.y;
	float now = floor(fract(TIME * (0.62 + 0.2 * fract(INSTANCE_CUSTOM.x * 7.0)) + INSTANCE_CUSTOM.x) * count);
	frame = vec2(mod(now, grid.x), floor(now / grid.x));
	strength_here = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec4 s = texture(sheet, (clamp(UV, 0.004, 0.996) + frame) / grid);
	float lens = smoothstep(0.5, 2.2, -VERTEX.z);
	vec4 c = vfx_paint(s.r, s.g, s.b, s.a, 1.0 - smoothstep(0.0, 0.3, strength_here), 1.0, lens);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
