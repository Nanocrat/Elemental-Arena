// Water in the giant's basin: dark, with rings running out from where the thread lands.
shader_type spatial;
render_mode unshaded;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.05, 0.22, 0.28);
uniform vec3 pale : source_color = vec3(0.55, 0.86, 0.90);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float wobble = texture(valley_noise, UV * 0.35 + TIME * 0.02).g;
	float r = length(p) + (wobble - 0.5) * 0.12;
	float ring = smoothstep(0.86, 1.0, sin((r * 4.0 - TIME * 1.3) * 6.2831)) * (1.0 - smoothstep(0.2, 1.0, r));
	ALBEDO = mix(deep, pale, clamp(ring * 0.8 + smoothstep(0.62, 0.7, wobble) * 0.5 + 1.0 - smoothstep(0.05, 0.22, r), 0.0, 1.0));
}
