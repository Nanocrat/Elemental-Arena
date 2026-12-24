// The dojo's ink outline (outline.gdshader) that also follows swinging lamps and cloth, and lets go of far roofs.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.11, 0.07, 0.07, 1.0);
uniform float width : hint_range(0.0, 0.02) = 0.0011;
uniform float sway = 0.028;
// Beyond this many metres the line is gone (rows of roof tiles would crawl).
uniform float reach = 1000.0;
uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;

vec3 swing(vec3 p, float hang, float phase, float strength) {
	float gust = 0.35 + 1.3 * smoothstep(0.35, 0.7, textureLod(valley_noise, p.xz * 0.012 - TIME * vec2(0.03, 0.017), 0.0).g);
	float beat = 0.95 + 0.5 * fract(phase * 7.3);      // one tempo for the whole piece, or it would shear apart over time
	return vec3(sin(TIME * beat + phase * 6.28), 0.0, 0.8 * sin(TIME * beat * 0.83 + phase * 17.0)) * hang * strength * gust;
}

void vertex() {
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	if (UV2.y > 0.0) {
		world.xyz += swing(world.xyz, UV2.x, UV2.y, sway);
	}
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * world);
	vec3 way = normalize((MODELVIEW_MATRIX * vec4(COLOR.gba * 2.0 - 1.0, 0.0)).xyz);
	vec2 offset = (PROJECTION_MATRIX * vec4(way, 0.0)).xy;
	offset = length(offset) > 0.0001 ? normalize(offset) : offset;
	offset.x *= VIEWPORT_SIZE.y / max(VIEWPORT_SIZE.x, 1.0);
	// Thinner in the distance than it used to be: far lattice and tiles stay clean.
	clip.xy += offset * width * 2.0 * min(clip.w, 11.0) * clamp(clip.w / 3.0, 0.6, 1.0) * (1.0 - 0.6 * smoothstep(25.0, 80.0, clip.w)) * (1.0 - smoothstep(reach * 0.6, reach, clip.w));
	if (clip.w > reach) {
		clip = vec4(0.0, 0.0, -2.0, 1.0);
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
