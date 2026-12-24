// The colony under the roof: bats that hang asleep and, when the floor moves, pour out, wheel under the vault
// and come home. Flown here; ColosseumLife only says how long ago they were frightened.
// Instance custom data: x = random, y = which way round it flies (-1 / 1), z = delay in seconds, w = size.
shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled, skip_vertex_transform;
#include "res://shaders/valley/valley_light.gdshaderinc"

uniform float since = 1000.0;
uniform float flight_seconds = 13.0;

vec3 course(vec3 home, float t, vec4 own) {
	float a0 = atan(home.z, home.x);
	float r0 = length(home.xz);
	float out_ = smoothstep(0.0, 2.2, t) * (1.0 - smoothstep(flight_seconds - 3.0, flight_seconds, t));
	float a = a0 + own.y * (t * 0.62 - 0.62 * 0.8 * (1.0 - exp(-t)));
	// Whole turns bring everyone back to where they started.
	float whole = own.y * 6.2831853;
	float total = own.y * 0.62 * (flight_seconds - 0.8);
	a += (whole - total) * smoothstep(0.0, flight_seconds, t);
	float r = mix(r0, 17.0 + 5.5 * sin(t * 0.9 + own.x * 6.28) + own.x * 4.0, out_);
	float y = mix(home.y, 16.0 + 2.6 * sin(t * 1.3 + own.x * 19.0) + own.x * 2.5, out_);
	vec3 p = vec3(cos(a) * r, y, sin(a) * r);
	return p + out_ * 0.5 * vec3(sin(t * 5.0 + own.x * 50.0), sin(t * 6.3 + own.x * 31.0), cos(t * 5.6 + own.x * 23.0));
}

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	vec3 home = MODEL_MATRIX[3].xyz;
	float t = clamp(since - own.z, 0.0, flight_seconds);
	float flying = smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(flight_seconds - 0.4, flight_seconds, t));
	vec3 at = course(home, t, own);
	vec3 ahead = normalize(course(home, t + 0.08, own) - at + vec3(0.0001, 0.0, 0.0));
	// Asleep: head down, wings wrapped round the body.
	vec3 facing = normalize(mix(vec3(0.02, -1.0, 0.02), ahead, flying));
	vec3 top = abs(facing.y) > 0.9 ? normalize(vec3(cos(own.x * 40.0), 0.0, sin(own.x * 40.0))) : vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(facing, top));
	vec3 up = cross(right, facing);
	float wing = UV.x;
	float beat = sin(TIME * 21.0 + own.x * 40.0 - wing * 1.4);
	float angle = mix(1.5, beat * 0.95 + 0.12, flying) * smoothstep(0.0, 0.25, wing);
	vec3 v = VERTEX;
	float side = sign(v.x);
	float span = abs(v.x) * mix(0.42, 1.0, flying);
	v.x = side * cos(angle) * span;
	v.y += sin(angle) * span * mix(-0.4, 1.0, flying);
	world_position = at + (right * v.x + up * v.y - facing * v.z) * own.w;
	VERTEX = (VIEW_MATRIX * vec4(world_position, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(right * NORMAL.x + up * NORMAL.y - facing * NORMAL.z, 0.0)).xyz);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
