// The one sunbeam: the lit air under the opening, a slanting column from the roof to its pool on the floor.
// Drawn on the back faces of a leaning cylinder (ART_Beam); each pixel walks the lit part of its view ray.
// Rays keep their place across the beam all the way down, so the ragged edge of the opening draws long
// soft streaks, and slow dust drifts through them.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 spot = vec3(0.0);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.84, 0.58);
uniform float radius = 8.0;
uniform float height = 30.0;
uniform float strength = 0.03;

const int STEPS = 9;

varying vec3 world;

void vertex() {
	// Across the beam the circle lies level, as the opening does; up it leans with the sun.
	world = spot + vec3(VERTEX.x, 0.0, VERTEX.z) * radius * 1.12 + sun_way * (VERTEX.y * height / sun_way.y);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

vec2 across(vec3 p) {
	return (p - sun_way * (p.y / sun_way.y) - spot).xz / radius;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 way = world - eye;
	float reach = length(way);
	way /= reach;
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float solid = length(back.xyz / back.w);
	// Where the ray enters and leaves the slanting column.
	vec2 at = across(eye);
	vec2 run = (way - sun_way * (way.y / sun_way.y)).xz / radius;
	float a = dot(run, run);
	float b = dot(at, run);
	float c = dot(at, at) - 1.25;
	float inside = b * b - a * c;
	if (inside <= 0.0) {
		discard;
	}
	float root = sqrt(inside);
	float near = max((-b - root) / a, 0.0);
	float far = min((-b + root) / a, solid);
	if (abs(way.y) > 0.0001) {
		float floor_at = -eye.y / way.y;
		float roof_at = (height - eye.y) / way.y;
		near = max(near, min(floor_at, roof_at));
		far = min(far, max(floor_at, roof_at));
	}
	if (far <= near) {
		discard;
	}
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float light = 0.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + way * mix(near, far, (float(i) + jitter) / float(STEPS));
		vec2 q = across(p);
		float ragged = textureLod(valley_noise, q * 0.21 + 0.13, 0.0).g;
		float rim = length(q) + (ragged - 0.5) * 0.5;
		float dust = textureLod(valley_noise, vec2(q.x * 0.35 + q.y * 0.2 + TIME * 0.006, p.y * 0.022 - TIME * 0.004), 0.0).g;
		float column = (1.0 - smoothstep(0.82, 1.0, rim)) * mix(0.55, 1.5, 1.0 - smoothstep(0.0, 0.75, rim));
		// Gone before it reaches the fighters: the pool on the floor takes over from there.
		light += column * mix(0.6, 1.3, smoothstep(0.3, 0.7, dust)) * smoothstep(3.5, 17.0, p.y) * (1.0 - smoothstep(25.0, 30.0, p.y));
	}
	float depth = (far - near) / float(STEPS);
	// Stronger looking up towards the sun than down along the light; thinner close to the eye, so fighters stay clear.
	float toward = mix(0.7, 1.5, pow(clamp(dot(way, sun_way) * 0.5 + 0.5, 0.0, 1.0), 3.0));
	float amount = 1.0 - exp(-light * depth * strength * toward);
	ALBEDO = sun_colour * amount * smoothstep(1.0, 14.0, far) ;
}
