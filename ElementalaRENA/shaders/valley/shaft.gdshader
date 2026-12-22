// A shaft of sunlight: a card that lies along the sun's direction and turns about it to face the camera.
// Custom data: x = width, y = length, z = phase, w = strength. VerdantArt keeps `sun_way`/`sun_colour` current.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_way = vec3(0.45, 0.77, 0.45);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.89, 0.72);

varying float power;
varying float phase;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 middle = foot + sun_way * INSTANCE_CUSTOM.y * 0.5;
	vec3 to_camera = INV_VIEW_MATRIX[3].xyz - middle;
	vec3 side = normalize(cross(sun_way, to_camera));
	vec3 at = foot + sun_way * INSTANCE_CUSTOM.y * VERTEX.y + side * INSTANCE_CUSTOM.x * VERTEX.x;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	phase = INSTANCE_CUSTOM.z;
	// The same drifting clouds that shade the ground (valley_light.gdshaderinc) switch the shafts off.
	float cloud = smoothstep(0.56, 0.68, textureLod(valley_noise, foot.xz * 0.0085 + TIME * vec2(0.0045, 0.0021), 0.0).g);
	// Strongest looking towards the sun, as real haze is.
	float toward = pow(clamp(dot(normalize(-to_camera), sun_way) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	power = INSTANCE_CUSTOM.w * (1.0 - cloud) * mix(0.35, 1.0, toward) * smoothstep(3.0, 9.0, length(to_camera));
}

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float streak = texture(valley_noise, vec2(UV.x * 0.16 + phase, TIME * 0.012 + phase)).g;
	float beam = pow(1.0 - across, 1.6) * mix(0.45, 1.0, smoothstep(0.35, 0.65, streak));
	float ends = smoothstep(0.0, 0.5, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float soft = clamp((-back.z / back.w + VERTEX.z) / 1.2, 0.0, 1.0);
	ALBEDO = sun_colour;
	ALPHA = beam * ends * soft * power;
}
