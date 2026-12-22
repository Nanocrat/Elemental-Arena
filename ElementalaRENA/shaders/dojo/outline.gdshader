// The game's inverted-hull ink outline (shaders/toon_outline.gdshader) for the Grand Dojo's flat-shaded pieces:
// it grows along the smooth direction stored in vertex colour g b a, so the line stays closed round hard edges.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.11, 0.07, 0.07, 1.0);
// Thickness as a fraction of the screen height, thinning out in the distance so far lattice stays clean.
uniform float width : hint_range(0.0, 0.02) = 0.0011;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 way = normalize((MODELVIEW_MATRIX * vec4(COLOR.gba * 2.0 - 1.0, 0.0)).xyz);
	vec2 offset = (PROJECTION_MATRIX * vec4(way, 0.0)).xy;
	offset = length(offset) > 0.0001 ? normalize(offset) : offset;
	offset.x *= VIEWPORT_SIZE.y / max(VIEWPORT_SIZE.x, 1.0);
	clip.xy += offset * width * 2.0 * min(clip.w, 14.0) * clamp(clip.w / 3.0, 0.6, 1.0);
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
