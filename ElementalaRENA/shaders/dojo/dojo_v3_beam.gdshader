// A shaft of sun from a high window: the instance stands at the window and the card runs from there along the sun
// to the floor, turned to face the camera. Custom data: x = width, y = height of the window, z = phase, w = strength.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_way = vec3(0.45, 0.77, 0.45);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.89, 0.72);

varying float power;
varying float phase;
varying float run;

void vertex() {
	vec3 window = MODEL_MATRIX[3].xyz;
	run = window.y / max(sun_way.y, 0.1);
	vec3 middle = window - sun_way * run * 0.5;
	vec3 to_camera = INV_VIEW_MATRIX[3].xyz - middle;
	vec3 side = cross(sun_way, to_camera);
	side /= max(length(side), 0.001);
	vec3 at = window - sun_way * run * (1.0 - VERTEX.y) + side * INSTANCE_CUSTOM.x * VERTEX.x * mix(1.35, 1.0, VERTEX.y);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	phase = INSTANCE_CUSTOM.z;
	vec3 foot = window - sun_way * run;
	float cloud = smoothstep(0.56, 0.68, textureLod(valley_noise, foot.xz * 0.0085 + TIME * vec2(0.0045, 0.0021), 0.0).g);
	float toward = pow(clamp(dot(normalize(-to_camera), sun_way) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	power = INSTANCE_CUSTOM.w * (1.0 - 0.8 * cloud) * mix(0.45, 1.0, toward) * smoothstep(2.0, 8.0, length(to_camera));
}

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float streak = texture(valley_noise, vec2(UV.x * 0.16 + phase, TIME * 0.010 + phase)).g;
	float mote = texture(valley_noise, vec2(UV.x * 0.5 + phase * 3.0, UV.y * 1.1 + TIME * 0.02)).g;
	float beam = pow(max(1.0 - across, 0.0), 1.4) * mix(0.35, 1.0, smoothstep(0.35, 0.65, streak)) * mix(0.75, 1.15, mote);
	float ends = smoothstep(0.0, 0.16, UV.y) * (1.0 - smoothstep(0.35, 1.05, UV.y));
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float behind = raw > 0.000001 && raw <= 1.0 ? -back.z / back.w : 10000.0;      // open sky, or no depth at all
	float soft = clamp((behind + VERTEX.z) / 1.6, 0.0, 1.0);
	ALBEDO = sun_colour;
	ALPHA = beam * ends * soft * power;
}
