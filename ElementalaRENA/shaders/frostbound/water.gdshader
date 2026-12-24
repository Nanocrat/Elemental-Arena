// Open water where a thin sheet broke: near black, slow oily swell, a cold glint of sky, slush along the ice.
// Vertex colour r = 0 in the middle to 1 at the edge; UV = metres from the middle. `frozen` 0-1: frost creeping in.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform vec3 water : source_color = vec3(0.035, 0.095, 0.125);
uniform vec3 crest : source_color = vec3(0.13, 0.29, 0.34);
uniform vec3 glint : source_color = vec3(0.50, 0.56, 0.62);
uniform vec3 slush : source_color = vec3(0.60, 0.70, 0.76);
// Seconds since the ice burst: rings run out from the middle.
uniform float since = 99.0;
uniform vec3 lamp_colour : source_color = vec3(1.0, 0.56, 0.22);

varying float edge;
varying vec2 at;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge = COLOR.r;
	at = vec2(UV.x, 1.0 - UV.y);
	float still = 1.0 - smoothstep(0.75, 1.0, edge);
	VERTEX.y += still * (0.05 * sin(TIME * 1.3 + at.x * 0.9 + at.y * 0.6) + 0.28 * exp(-since * 0.9) * sin(length(at) * 2.2 - since * 9.0));
}

void fragment() {
	vec3 look = normalize(world_position - CAMERA_POSITION_WORLD);
	float a = texture(valley_noise, at * 0.075 + TIME * vec2(0.012, 0.007)).g;
	float b = texture(valley_noise, at * 0.17 - TIME * vec2(0.010, 0.016)).b;
	float swell = a * 0.62 + b * 0.38;
	vec3 colour = mix(water, crest, smoothstep(0.44, 0.60, swell) * 0.55);
	float graze = pow(1.0 - clamp(-look.y, 0.0, 1.0), 3.0);
	colour = mix(colour, glint, smoothstep(0.585, 0.615, swell) * (0.20 + 0.55 * graze));
	float ring = sin(length(at) * 3.4 - since * 9.0) * exp(-since * 0.55);
	colour = mix(colour, glint, smoothstep(0.45, 0.62, ring) * 0.8);
	float lap = texture(valley_noise, at * 0.24 + 0.05 * sin(TIME * 0.8)).b;
	float shore = smoothstep(0.80, 0.95, edge + (lap - 0.5) * 0.34);
	colour = mix(colour, slush * mix(0.7, 1.0, lap), shore * 0.85);
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
