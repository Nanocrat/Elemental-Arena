// Pennants. The mesh lies along x from its pole (UV.x = metres out); here it is turned to the wind, sags in a breeze
// and cracks in a squall. Vertex colour a = 1 plain canvas .. 0 red; UV.y tells the two sides apart.
shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "../valley/valley_light.gdshaderinc"
#include "gale.gdshaderinc"

uniform vec3 canvas : source_color = vec3(0.66, 0.62, 0.60);
uniform vec3 red : source_color = vec3(0.50, 0.13, 0.11);

varying vec2 sail;
varying float kind;

void vertex() {
	vec3 pole = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float out_along = UV.x;
	// One half of the harbour is the other turned: its flags were built the other way round.
	pole.x -= out_along * (COLOR.b > 0.5 ? -1.0 : 1.0);
	float swift = mix(3.2, 13.0, gale);
	float wave = sin(TIME * swift - out_along * mix(2.6, 3.6, gale) + pole.x) * out_along * mix(0.10, 0.14, gale);
	vec2 way = normalize(wind);
	float droop = mix(0.42, 0.04, gale) * out_along * out_along * 0.30;
	float reach = out_along * mix(0.88, 1.0, gale);
	vec3 at = pole + vec3(way.x * reach + way.y * wave, -droop, way.y * reach - way.x * wave);
	world_position = at;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	vec3 normal = normalize(vec3(way.y, 0.25, -way.x) + vec3(way.x, 0.0, way.y) * cos(TIME * swift - out_along * 3.0 + pole.x) * 0.5);
	NORMAL = (UV.y > 0.0 ? 1.0 : -1.0) * normal;
	sail = UV;
	kind = COLOR.a;
}

void fragment() {
	float weave = texture(valley_noise, vec2(sail.x * 0.4, world_position.y * 0.3)).b;
	ALBEDO = mix(red, canvas, kind) * mix(0.82, 1.12, weave);
	ROUGHNESS = 1.0;
}
