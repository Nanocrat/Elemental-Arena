// Thin falling things: sand running out of the roof and the thread of water from the giant's jar.
// UV x across; metres from the top = 1 - UV y (the glTF exporter turns v over).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 body : source_color = vec3(0.62, 0.47, 0.30);
uniform vec3 bright : source_color = vec3(0.85, 0.68, 0.45);
uniform float speed = 0.5;
uniform float stretch = 0.05;
// 1 = pours without a break, lower = thins out now and then.
uniform float steady = 0.5;
uniform float solid = 0.45;

void fragment() {
	float down = 1.0 - UV.y;
	float side = abs(UV.x * 2.0 - 1.0);
	float strand = texture(valley_noise, vec2(UV.x * 0.8, down * stretch - TIME * speed)).g;
	float fine = texture(valley_noise, vec2(UV.x * 2.6 + 0.4, down * stretch * 1.8 - TIME * speed * 1.6)).b;
	float pulse = mix(smoothstep(0.35, 0.6, texture(valley_noise, vec2(0.31, TIME * 0.021 - down * 0.004)).g), 1.0, steady);
	float body_here = 1.0 - smoothstep(0.35, 1.0, side + (strand - 0.5) * 1.1);
	float start = smoothstep(0.0, 1.2, down);
	ALPHA = start * clamp(body_here * mix(0.12, 1.0, smoothstep(0.38, 0.62, fine)) * pulse * solid, 0.0, 1.0);
	ALBEDO = mix(body, bright, smoothstep(0.45, 0.62, fine));
}
