// Dust in the air: specks that drift on their own and flare up while they cross the sunbeam. All flown here,
// nothing by script. Instance custom data: x = phase, y = size in metres, z = speed.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;

uniform vec3 spot = vec3(0.0);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.90, 0.70);
uniform float radius = 11.0;

varying float power;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831;
	float t = TIME * INSTANCE_CUSTOM.z;
	vec3 at = MODEL_MATRIX[3].xyz;
	at.y = mod(at.y - t * 0.22, 17.0) + 0.15;
	at += vec3(sin(t * 0.31 + phase), 0.35 * sin(t * 0.47 + phase * 2.0), cos(t * 0.27 + phase * 1.7)) * 1.3;
	vec2 q = (at - sun_way * (at.y / sun_way.y) - spot).xz / radius;
	float lit = 1.0 - smoothstep(0.7, 1.0, length(q));
	vec3 view = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float size = max(INSTANCE_CUSTOM.y, -view.z * 0.0011);      // never thinner than a pixel, so it doesn't flicker
	power = lit * (INSTANCE_CUSTOM.y / size) * (0.55 + 0.45 * sin(t * 1.9 + phase * 3.0)) * smoothstep(2.5, 7.0, -view.z);
	VERTEX = view + vec3(VERTEX.xy * size * step(0.01, power), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = sun_colour * power * 0.75 * (1.0 - smoothstep(0.25, 1.0, r));
}
