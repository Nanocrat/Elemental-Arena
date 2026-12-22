// The lavafalls and the Ember Spire's inside: heavy strands sinking slowly, bright at the lip and darkening down.
// UV x across, UV y metres from the top.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 crust : source_color = vec3(0.20, 0.05, 0.04);
uniform vec3 body : source_color = vec3(0.70, 0.11, 0.03);
uniform vec3 hot : source_color = vec3(1.0, 0.40, 0.07);
uniform vec3 core : source_color = vec3(1.0, 0.76, 0.32);
uniform float drop = 16.0;
uniform float speed = 0.05;
uniform float eruption = 0.0;
uniform bool torn_sides = true;

void vertex() {
	VERTEX += NORMAL * sin(UV.y * 1.1 - TIME * 1.2 + UV.x * 7.0) * 0.05;
}

void fragment() {
	float t = clamp((1.0 - UV.y) / drop + 0.0, 0.0, 1.0);
	float along = 1.0 - UV.y;
	float broad = texture(valley_noise, vec2(UV.x * 0.55, along * 0.028 - TIME * speed)).g;
	float strand = texture(valley_noise, vec2(UV.x * 0.9 + 0.3, along * 0.040 - TIME * speed * 1.7)).b;
	float heat = broad * 0.55 + strand * 0.55 + (1.0 - t) * 0.16 + eruption * 0.25;
	vec3 colour = mix(crust, body, smoothstep(0.36, 0.42, heat));
	colour = mix(colour, hot, smoothstep(0.52, 0.58, heat));
	colour = mix(colour, core, smoothstep(0.70, 0.76, heat));
	float side = abs(UV.x * 2.0 - 1.0);
	float torn = texture(valley_noise, vec2(UV.x * 0.8, along * 0.02 - TIME * speed * 0.8)).g;
	if (torn_sides && side + (torn - 0.5) * 0.4 > 0.93) {
		discard;
	}
	ALBEDO = colour * mix(1.0, 1.3, smoothstep(0.6, 0.8, heat));
}
