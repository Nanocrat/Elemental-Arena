// The lighthouse beam: a flat card along the piece's x axis that rolls to face the camera. The mesh's v runs -1 to 1
// along it; glTF turns that into 1 - v.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 warm : source_color = vec3(1.0, 0.714, 0.361);
uniform float strength = 0.34;

varying float power;
varying float reach;

void vertex() {
	vec3 lamp = MODEL_MATRIX[3].xyz;
	vec3 way = normalize(MODEL_MATRIX[0].xyz);
	vec3 on = lamp + way * VERTEX.x;
	vec3 to_camera = INV_VIEW_MATRIX[3].xyz - on;
	vec3 side = normalize(cross(way, to_camera));
	// Brightest when it comes toward you, as a real beam in haze.
	power = mix(0.45, 1.0, clamp(dot(way * sign(VERTEX.x), normalize(to_camera)) * 0.5 + 0.5, 0.0, 1.0));
	reach = 1.0 - UV.y;
	float wide = 0.7 + abs(reach) * 5.5;
	VERTEX = (VIEW_MATRIX * vec4(on + side * wide * (UV.x * 2.0 - 1.0), 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float across = max(1.0 - abs(UV.x * 2.0 - 1.0), 0.0);
	float along = min(abs(reach), 1.0);
	float haze = texture(valley_noise, vec2(along * 0.7 - TIME * 0.02, UV.x * 0.12)).g;
	ALBEDO = warm;
	ALPHA = pow(across, 1.7) * pow(1.0 - along, 1.6) * mix(0.6, 1.0, haze) * power * strength;
}
