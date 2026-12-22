shader_type spatial;
// High Tide's flood: a flat sheet of drawn water on the unit card, laid flat. Two tones of blue
// with long foam lines drifting outward, a torn foam rim at exactly `radius`, and ice that
// closes in from the edge as `frost` rises (0 water .. 1 frozen solid, split into plates).
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled;

uniform float radius = 12.0;
uniform float frost : hint_range(0.0, 1.0) = 0.0;
uniform vec4 deep : source_color = vec4(0.05, 0.33, 0.72, 1.0);
uniform vec4 body : source_color = vec4(0.16, 0.55, 0.92, 1.0);
uniform vec4 foam : source_color = vec4(0.88, 0.97, 1.0, 1.0);
uniform vec4 ice_low : source_color = vec4(0.46, 0.74, 0.94, 1.0);
uniform vec4 ice_high : source_color = vec4(0.90, 0.98, 1.0, 1.0);

varying vec2 metres;

void vertex() {
	VERTEX = vec3(VERTEX.x * 2.0, 0.0, -VERTEX.y * 2.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
	metres = VERTEX.xz * radius;
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1.0, 0.0)).x, f.x), mix(hash2(i + vec2(0.0, 1.0)).x, hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

// x: distance to the nearest plate's edge, y: that plate's own value.
vec2 plates(vec2 p) {
	vec2 cell = floor(p);
	float first = 9.0;
	float second = 9.0;
	float own = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 at = cell + vec2(float(x), float(y));
			vec2 h = hash2(at);
			float d = distance(p, at + h);
			if (d < first) {
				second = first;
				first = d;
				own = h.y;
			} else {
				second = min(second, d);
			}
		}
	}
	return vec2(second - first, own);
}

void fragment() {
	float r = length(metres) / radius;
	vec2 flow = metres - normalize(metres + vec2(0.001)) * TIME * 0.7;
	float slow = value_noise(flow * vec2(0.8, 0.55) + vec2(TIME * 0.10, 0.0)) * 0.6 + value_noise(flow * 1.7) * 0.4;
	float aa = fwidth(slow) + 0.004;
	vec3 colour = mix(deep.rgb, body.rgb, smoothstep(0.47 - aa, 0.47 + aa, slow));
	colour = mix(colour, deep.rgb * 0.72, 1.0 - smoothstep(0.30 - aa, 0.30 + aa, slow));
	// Foam: thin lines along one contour, broken up so they never close into cells.
	float broken = smoothstep(0.34, 0.46, value_noise(metres * 0.6 + vec2(0.0, TIME * 0.2)));
	float line = (1.0 - smoothstep(0.016, 0.016 + aa * 1.5, abs(slow - 0.60))) * broken;
	float rim_noise = value_noise(metres * 1.4 + TIME * 0.5) * 0.5 + value_noise(metres * 3.1 - TIME * 0.4) * 0.5;
	float rim = smoothstep(0.94 - rim_noise * 0.07, 0.95 - rim_noise * 0.07, r);
	colour = mix(colour, foam.rgb, max(line * 0.85, rim));
	// Ice closes in from the edge; at 1 the whole flood is solid.
	float front = 1.0 - frost * 1.25 + (rim_noise - 0.5) * 0.30;
	float frozen = smoothstep(front - 0.01, front + 0.01, r) * step(0.001, frost);
	vec2 plate = plates(metres * 0.62);
	vec3 ice = mix(ice_low.rgb, ice_high.rgb, 0.25 + 0.6 * plate.y);
	ice = mix(ice_high.rgb * 1.15, ice, smoothstep(0.02, 0.05, plate.x));
	colour = mix(colour, ice, frozen);
	float lip = (1.0 - smoothstep(0.0, 0.035, abs(r - front))) * step(0.001, frost) * step(frost, 0.99);
	colour = mix(colour, foam.rgb * 1.2, lip);
	ALBEDO = colour;
	ALPHA = step(r, 0.985 + (rim_noise - 0.5) * 0.03) * mix(0.90, 0.97, frozen);
}
