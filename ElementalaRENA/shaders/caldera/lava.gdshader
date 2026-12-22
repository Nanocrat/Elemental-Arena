// The lava: dark crust plates drifting on a slow, deep red current, bright joints between them, hottest along
// the middle. Kept darker and redder than Fire's own effects, so those stay readable in front of it.
// UV = metres across and along; colour r, g = flow, b = 0 at the bank to 1 mid-stream.
shader_type spatial;
render_mode unshaded;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 crust : source_color = vec3(0.16, 0.055, 0.055);
uniform vec3 body : source_color = vec3(0.62, 0.09, 0.03);
uniform vec3 hot : source_color = vec3(0.98, 0.33, 0.06);
uniform vec3 core : source_color = vec3(1.0, 0.66, 0.22);
uniform float eruption = 0.0;     // 0-1: brighter, faster, fewer plates

// The same shader draws the lava risen over its banks (CinderEruption).
uniform float rise = 1.0;         // 0 = down in the channel, 1 = at the mesh's own level
uniform float cooled = 0.0;       // 0-1: crust to walk on
uniform float melt = 0.0;         // 0-1: the crust cracks and glows
uniform float clock = -1.0;       // its own time; below 0 = TIME

const float CALM_LEVEL = -0.75;

varying float middle;
varying vec3 at;

void vertex() {
	middle = COLOR.b;
	float now = clock < 0.0 ? TIME : clock;
	VERTEX.y = mix(CALM_LEVEL, VERTEX.y, rise);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swell = textureLod(valley_noise, UV * vec2(0.06, 0.05) - vec2(0.0, now * 0.02), 0.0).g - 0.5;
	VERTEX.y += swell * 0.22 * (1.0 - cooled) * smoothstep(0.0, 0.3, middle);
}

void fragment() {
	float now = clock < 0.0 ? TIME : clock;
	float pace = mix(0.35, 1.0, smoothstep(0.0, 0.5, middle));
	// The middle outruns the edges: two copies of the drift fade into each other so the plates never smear.
	float cycle = now * 0.09;
	float a = fract(cycle);
	float b = fract(cycle + 0.5);
	// glTF flips v on import, so downstream is minus v.
	vec2 uv = UV * vec2(0.085, 0.062);
	uv.x += (texture(valley_noise, UV * 0.05).g - 0.5) * 0.12;
	vec2 drift = vec2(0.0, 0.42 * pace);
	float web_a = texture(valley_noise, uv + drift * a).r;
	float web_b = texture(valley_noise, uv + vec2(0.37, 0.21) + drift * b).r;
	float web = mix(web_a, web_b, abs(a * 2.0 - 1.0));
	float cloud = texture(valley_noise, UV * 0.09 + vec2(0.0, now * 0.026)).g;
	float fine = texture(valley_noise, UV * 0.31 + vec2(0.0, now * 0.05)).b;
	float heat = web * 0.80 + (cloud - 0.42) * 0.55 + (fine - 0.5) * 0.25 + 0.08 * smoothstep(0.1, 0.8, middle) + eruption * 0.35;
	float glowing = melt * (0.75 + 0.25 * sin(TIME * 9.0));
	heat = mix(heat, web * (0.12 + 1.05 * glowing) + 0.16 * glowing, cooled);
	// Flat steps of colour, like the paint elsewhere.
	vec3 base = mix(crust, vec3(0.055, 0.045, 0.06) * mix(0.7, 1.7, step(0.5, cloud)) * mix(0.8, 1.2, fine), cooled);
	vec3 colour = mix(base, body, smoothstep(0.14, 0.20, heat));
	colour = mix(colour, mix(body, hot, 0.55), smoothstep(0.34, 0.40, heat));
	colour = mix(colour, hot, smoothstep(0.56, 0.62, heat));
	colour = mix(colour, core, smoothstep(0.84, 0.92, heat));
	// A thin glowing rim where it grinds along the bank.
	float rim = 1.0 - smoothstep(0.03, 0.12, middle + (fine - 0.5) * 0.10);
	colour = mix(colour, hot, rim * 0.8 * (1.0 - cooled));
	colour = mix(colour, vec3(0.012, 0.010, 0.014), cooled * smoothstep(0.35, 0.75, web) * (1.0 - glowing));
	ALBEDO = colour * mix(1.0, 1.35, smoothstep(0.55, 0.95, heat)) * (1.0 + 0.3 * eruption);
}
