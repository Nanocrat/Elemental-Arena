// The koi pond: still, dark green water that mirrors the sky, the maples and the hall's white wall as painted bands,
// with slow rings, small ripples round waders and a clear view of the fish near your feet.
shader_type spatial;
render_mode unshaded, depth_draw_always;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 clear : source_color = vec3(0.60, 0.74, 0.55);
uniform vec3 deep : source_color = vec3(0.050, 0.135, 0.120);
uniform vec3 sky_low : source_color = vec3(0.95, 0.84, 0.68);
uniform vec3 sky_high : source_color = vec3(0.42, 0.62, 0.80);
uniform vec3 leaves : source_color = vec3(0.62, 0.22, 0.10);
// x, z, age in seconds of the latest rings (leaping fish, the bamboo spout, wading fighters); age < 0 = none.
uniform vec4 rings[8];

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	vec2 slow = vec2(texture(valley_noise, p * 0.11 + TIME * vec2(0.010, 0.006)).b, texture(valley_noise, p * 0.11 + 0.5 - TIME * vec2(0.007, 0.011)).b) - 0.5;
	vec2 fine = vec2(texture(valley_noise, p * 0.45 + TIME * vec2(0.016, -0.02)).b, texture(valley_noise, p * 0.45 + 0.37 - TIME * vec2(0.021, 0.012)).b) - 0.5;
	vec2 slope = slow * 0.055 + fine * 0.03;
	float line = 0.0;
	for (int i = 0; i < 8; i++) {
		if (rings[i].z >= 0.0) {
			vec2 off = p - rings[i].xy;
			float d = length(off);
			float front = rings[i].z * 0.95;
			float band = exp(-pow((d - front) * 5.0, 2.0)) + 0.6 * exp(-pow((d - front * 0.62) * 6.0, 2.0));
			band *= exp(-rings[i].z * 1.5) * rings[i].w;
			slope += off / max(d, 0.05) * band * 0.10;
			line += band;
		}
	}
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float behind = raw > 0.000001 && raw <= 1.0 ? -back.z / back.w : 10000.0;      // open sky, or no depth at all
	vec3 to_eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float depth = clamp(behind + VERTEX.z, 0.0, 6.0) * abs(to_eye.y);
	vec3 bed = textureLod(screen_texture, SCREEN_UV + slope * 0.35 * smoothstep(0.0, 0.3, depth), 0.0).rgb;
	vec3 colour = mix(bed * clear, deep, smoothstep(0.10, 0.85, depth) * 0.86);
	// Painted reflection: looking along the mirrored ray, warm haze low, blue above, a broken band of maple between.
	vec3 mirror = reflect(-to_eye, normalize(vec3(slope.x * 2.2, 1.0, slope.y * 2.2)));
	float h = clamp(mirror.y, 0.0, 1.0);
	vec3 seen = mix(sky_low, sky_high, smoothstep(0.08, 0.6, h));
	float crowns = smoothstep(0.42, 0.52, texture(valley_noise, vec2(atan(mirror.x, mirror.z) * 0.55, 0.3)).g * 0.7 + 0.32 - h * 1.1);
	seen = mix(seen, mix(leaves, vec3(0.20, 0.26, 0.10), step(0.5, fract(atan(mirror.x, mirror.z) * 1.3))), crowns * 0.75);
	float fresnel = 0.06 + 0.94 * pow(1.0 - clamp(dot(to_eye, vec3(0.0, 1.0, 0.0)), 0.0, 1.0), 2.6);
	colour = mix(colour, seen, clamp(fresnel, 0.0, 0.78));
	colour += line * 0.22;
	float glint = smoothstep(0.80, 0.86, texture(valley_noise, p * 0.8 + TIME * 0.018).b * 0.75 + slow.x * 0.5 + 0.14);
	colour += glint * 0.30;
	float edge = 1.0 - smoothstep(0.015, 0.05, depth + (fine.x) * 0.05);
	ALBEDO = mix(colour, vec3(0.80, 0.86, 0.74), edge * 0.55);
}
