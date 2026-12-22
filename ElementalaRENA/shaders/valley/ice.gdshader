// Frozen river crossing: pale facets, deeper blue below the surface, hairline cracks and a cold rim.
shader_type spatial;
render_mode specular_disabled;
#include "valley_light.gdshaderinc"

uniform vec3 top_colour : source_color = vec3(0.56, 0.78, 0.88);
uniform vec3 deep_colour : source_color = vec3(0.13, 0.40, 0.60);

varying vec3 rest;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rest = VERTEX;
}

void fragment() {
	float cloud = texture(valley_noise, rest.xz * 0.11).g;
	float crack = abs(texture(valley_noise, rest.xz * 0.13 + 0.4).b - 0.5);
	vec3 colour = mix(deep_colour, top_colour, smoothstep(-0.35, 0.05, rest.y));
	colour *= mix(0.72, 1.02, smoothstep(0.35, 0.65, cloud));
	colour = mix(colour, vec3(0.88, 0.97, 1.0), (1.0 - smoothstep(0.006, 0.022, crack)) * 0.75);
	ALBEDO = colour;
	EMISSION = vec3(0.45, 0.8, 1.0) * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * 0.12;
	ROUGHNESS = 0.4;
}
