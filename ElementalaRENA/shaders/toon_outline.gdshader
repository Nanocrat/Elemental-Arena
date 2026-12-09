// Inverted-hull ink outline: the back faces, pushed out along the normal in screen space so
// the line stays about the same thickness at any distance. Used as a next_pass.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.07, 0.06, 0.1, 1.0);
// Thickness as a fraction of the screen height.
uniform float width : hint_range(0.0, 0.02) = 0.0028;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 view_normal = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 offset = (PROJECTION_MATRIX * vec4(view_normal, 0.0)).xy;
	if (length(offset) > 0.0001) {
		offset = normalize(offset);
	}
	float aspect = VIEWPORT_SIZE.x / max(VIEWPORT_SIZE.y, 1.0);
	offset.x /= aspect;
	// Thin out a little up close so faces aren't swallowed by the line.
	clip.xy += offset * width * 2.0 * min(clip.w, 12.0) * clamp(clip.w / 3.0, 0.6, 1.0);
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
