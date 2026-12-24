// The sea of mist between the ranges: flat rings whose billows drift. Vertex colour r fades the rims.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 lit : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 shade : source_color = vec3(0.80, 0.83, 0.90);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz * 0.0032 + TIME * vec2(0.0011, 0.0005);
	float n = texture(valley_noise, p).g * 0.6 + texture(valley_noise, p * 2.7 + 0.3).g * 0.4;
	float toward = texture(valley_noise, p + vec2(0.012, 0.009)).g * 0.6 + texture(valley_noise, p * 2.7 + 0.33).g * 0.4;
	ALBEDO = mix(shade, lit, smoothstep(-0.05, 0.07, n - toward + 0.02));
	ALPHA = smoothstep(0.36, 0.60, n) * COLOR.r * 0.9;
}
