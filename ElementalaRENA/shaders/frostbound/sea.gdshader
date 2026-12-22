// Open water beyond the breakwater: near black, with thin wave glints that thin out toward the horizon.
shader_type spatial;
render_mode unshaded;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 water : source_color = vec3(0.063, 0.141, 0.180);
uniform vec3 glint : source_color = vec3(0.36, 0.42, 0.48);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float a = texture(valley_noise, at.xz * vec2(0.030, 0.075) + TIME * vec2(0.004, 0.009)).g;
	float b = texture(valley_noise, at.xz * vec2(0.055, 0.14) - TIME * vec2(0.006, 0.004)).b;
	float crest = smoothstep(0.60, 0.66, a * 0.6 + b * 0.5);
	ALBEDO = mix(water * mix(0.8, 1.25, a), glint, crest * 0.5);
}
