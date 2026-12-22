// The river: clear at the edge and deep green-blue in the middle, painted ripple lines carried by the
// current (vertex colour r, g = direction, b = speed), foam where it meets banks and stones, sun glints.
shader_type spatial;
render_mode unshaded, depth_draw_always, cull_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow : source_color = vec3(0.45, 0.80, 0.74);
uniform vec3 deep : source_color = vec3(0.07, 0.37, 0.46);
uniform vec3 foam : source_color = vec3(0.95, 0.99, 0.96);
uniform vec3 sky : source_color = vec3(0.66, 0.84, 0.95);
// Flash flood (ValleyFlood): the river darkens, then a wave runs down it. Metres from the pool, -1 = none.
uniform float gloom = 0.0;
uniform float surge_front = -1.0;
const float SURGE_LENGTH = 11.0;
// Charged water (ValleyElements): x, z, reach.
uniform vec3 charge_at = vec3(0.0, 0.0, 1.0);
uniform float charge = 0.0;

varying vec3 at;
varying float surge;     // height of the flood wave here, 0-1
varying float behind;    // metres behind its front

float layer(vec2 uv, vec2 flow, float t) {
	return texture(valley_noise, uv - flow * t).r;
}

void vertex() {
	float along = 1.0 - UV.y;                          // glTF flips v on import
	behind = surge_front - along;
	surge = 0.0;
	if (surge_front >= 0.0 && along >= -0.01) {           // the pool's disc has no place along the river
		float across = UV.x / 4.05;
		surge = smoothstep(-0.3, 1.5, behind) * (1.0 - smoothstep(SURGE_LENGTH * 0.2, SURGE_LENGTH, behind));
		float chop = textureLod(valley_noise, vec2(UV.x * 0.16, UV.y * 0.11 - TIME * 0.9), 0.0).b;
		VERTEX.y += surge * (1.0 - 0.75 * across * across) * (1.15 + (chop - 0.4) * 1.5);
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 flow = normalize(COLOR.rg * 2.0 - 1.0 + 0.0001);
	vec2 across = vec2(-flow.y, flow.x);
	// Two copies of the ripple drift with the current and fade into each other, so bends never smear.
	float cycle = TIME * 0.32;
	float a = fract(cycle);
	float b = fract(cycle + 0.5);
	// Stretched along the current, so ripples run with the river instead of forming a net.
	vec2 uv = UV * vec2(0.2, 0.12);
	float calm = texture(valley_noise, at.xz * 0.045 - flow * TIME * 0.02).g;
	float ripple = mix(layer(uv, vec2(0.0, 1.0), a * 0.3), layer(uv + 0.37, vec2(0.0, 1.0), b * 0.3), abs(a * 2.0 - 1.0));
	float fine = texture(valley_noise, at.xz * 0.43 - flow * TIME * 0.21).b;
	vec2 bend = (across * (ripple - 0.3) + flow * (fine - 0.5)) * 0.012;

	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float water = clamp((-back.z / back.w) + VERTEX.z, 0.0, 6.0);
	float depth = water * abs(normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz).y);
	vec3 bed = textureLod(screen_texture, SCREEN_UV + bend * smoothstep(0.0, 0.4, depth), 0.0).rgb;
	vec3 colour = mix(bed * mix(vec3(1.0), shallow * 1.25, smoothstep(0.0, 0.35, depth)), deep, smoothstep(0.15, 1.05, depth) * 0.82);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	colour = mix(colour, sky, clamp(fresnel * 0.62, 0.0, 0.55));
	// Painted current lines: bright cores with a softer band around them.
	float lines = smoothstep(0.74, 0.82, ripple + (fine - 0.5) * 0.35);
	float band = smoothstep(0.3, 0.42, ripple + (fine - 0.5) * 0.3);
	colour = mix(colour, mix(shallow, foam, 0.35), band * 0.28 * smoothstep(0.3, 0.6, calm));
	colour = mix(colour, foam, lines * 0.55 * smoothstep(0.1, 0.5, depth) * smoothstep(0.42, 0.6, calm));
	// Foam: a solid rim at the edge, then a broken wash that breathes in and out.
	float breathe = 0.16 + 0.05 * sin(TIME * 1.1 + at.x * 0.6 + at.z * 0.4);
	float edge = 1.0 - smoothstep(0.012, 0.03, depth - (fine - 0.5) * 0.11);
	float wash = step(depth, breathe) * smoothstep(0.42, 0.5, ripple + fine * 0.45 - depth * 0.8);
	colour = mix(colour, foam, clamp(edge * 0.95 + wash * 0.8, 0.0, 1.0));
	float glint = smoothstep(0.86, 0.9, texture(valley_noise, at.xz * 0.9 + flow * TIME * -0.35).b * 0.7 + ripple * 0.45);
	colour += glint * 0.55;
	// The flood: muddy and dark, torn into foam at the front and in streaks behind it.
	colour = mix(colour, colour * vec3(0.52, 0.55, 0.52) + vec3(0.03, 0.025, 0.01), gloom * 0.95);
	if (surge > 0.0) {
		// Deep green body, a white crest just behind the lip, foam torn into streaks along its back.
		float streak = texture(valley_noise, vec2(UV.x * 0.42, UV.y * 0.075 + TIME * 0.95)).b;
		float clot = texture(valley_noise, at.xz * 0.34 + flow * TIME * -0.9).b;
		float place = behind + (clot - 0.5) * 2.4;
		vec3 body = mix(vec3(0.05, 0.22, 0.24), vec3(0.22, 0.52, 0.50), smoothstep(0.35, 0.65, streak));
		colour = mix(colour, body, smoothstep(0.05, 0.5, surge) * 0.9);
		float crest = smoothstep(0.35, 0.75, place) * (1.0 - smoothstep(1.7, 2.5, place));
		float toe = smoothstep(-0.55, -0.25, place) * (1.0 - smoothstep(-0.1, 0.15, place));
		float back_foam = smoothstep(0.50, 0.57, streak * 0.6 + clot * 0.4) * smoothstep(1.2, 2.2, place);
		colour = mix(colour, foam, clamp(crest + toe * 0.8 + back_foam * 0.85 * surge, 0.0, 1.0));
	}
	if (charge > 0.0) {
		float near = 1.0 - smoothstep(charge_at.z * 0.6, charge_at.z, distance(at.xz, charge_at.xy));
		vec2 jolt = vec2(floor(TIME * 14.0) * 0.37, floor(TIME * 14.0) * 0.61);
		float web = abs(texture(valley_noise, at.xz * 0.075 + jolt).b - 0.5);
		float halo = 1.0 - smoothstep(0.0, 0.07, web);
		float arc = 1.0 - smoothstep(0.004, 0.016, web);
		// Dark violet water under bright branching arcs, so it never reads as foam.
		colour = mix(colour, vec3(0.10, 0.09, 0.42), near * charge * 0.8);
		colour += (vec3(0.22, 0.24, 0.95) * halo + vec3(1.0, 1.15, 1.5) * arc) * near * charge;
	}
	ALBEDO = colour;
}
