// The bowhead: wet black skin with a cold rim of sky, a white chin, scars. `bend` curls it about its shoulders
// (radians over its length); vertex colour r = tone, a = 1 black skin .. 0 white. World points under `surface` are dim.
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform vec3 skin : source_color = vec3(0.105, 0.125, 0.165);
uniform vec3 white : source_color = vec3(0.72, 0.74, 0.78);
uniform vec3 sheen : source_color = vec3(0.42, 0.52, 0.64);
uniform float bend = 0.0;

varying vec4 paint;
varying vec3 body;

void vertex() {
	paint = COLOR;
	body = VERTEX;
	// Curl in the plane of its back and belly.
	float turn = VERTEX.x / 6.0 * bend;
	float c = cos(turn);
	float s = sin(turn);
	float reach = abs(bend) > 0.001 ? 6.0 / bend : 0.0;
	vec3 straight = VERTEX;
	if (abs(bend) > 0.001) {
		VERTEX.x = (reach - straight.y) * s;
		VERTEX.y = reach - (reach - straight.y) * c;
		NORMAL.xy = mat2(vec2(c, s), vec2(-s, c)) * NORMAL.xy;
	}
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float scar = texture(valley_noise, vec2(body.x * 0.21 + body.z * 0.05, body.y * 0.9)).b;
	float mottle = texture(valley_noise, body.xy * 0.16 + body.z * 0.1).g;
	vec3 colour = skin * mix(0.6, 1.7, paint.r) * mix(0.85, 1.2, mottle);
	colour = mix(colour, skin * 2.8, smoothstep(0.70, 0.76, scar) * 0.5);
	colour = mix(white * mix(0.75, 1.08, mottle), colour, paint.a);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// Water running off it.
	float wet = smoothstep(0.55, 0.62, texture(valley_noise, vec2((world_position.x + world_position.z) * 0.35, world_position.y * 0.07 + TIME * 0.55)).b);
	ALBEDO = mix(colour, sheen, clamp(rim * 0.75 + wet * 0.30, 0.0, 0.8)) * mix(0.35, 1.0, smoothstep(-0.8, 0.1, world_position.y));
	ROUGHNESS = 1.0;
}
