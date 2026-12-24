// A thread of incense smoke on one upright card: it rises straight, then curls and spreads.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 colour : source_color = vec3(0.96, 0.92, 0.86);
uniform float strength = 0.5;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[3].xyz - foot));
	VERTEX = (VIEW_MATRIX * vec4(foot + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0), 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float loose = up * up;
	float sum = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float bend = texture(valley_noise, vec2(0.13 * k + 0.2, up * 0.30 - TIME * 0.045)).g - 0.5;
		float curl = sin(up * (9.0 + k * 2.0) - TIME * (1.1 + 0.2 * k) + k * 2.1);
		float x = UV.x - 0.5 - bend * loose * 1.1 - curl * loose * 0.10 - (k - 1.0) * 0.015;
		float wide = 0.012 + 0.085 * loose;
		sum += exp(-x * x / (wide * wide)) * mix(0.8, 0.28, up);
	}
	ALBEDO = colour;
	ALPHA = clamp(sum * strength * smoothstep(0.0, 0.02, up) * (1.0 - smoothstep(0.55, 1.0, up)) * smoothstep(0.5, 0.36, abs(UV.x - 0.5)), 0.0, 0.8);
}
