// Steam vent mouths: pale mineral crust round a glowing throat (vertex colour r = crust, b = glow).
shader_type spatial;
render_mode specular_disabled;
#include "../valley/valley_light.gdshaderinc"

uniform vec3 low : source_color = vec3(0.13, 0.11, 0.14);
uniform vec3 pale : source_color = vec3(0.40, 0.385, 0.37);
uniform vec3 glow : source_color = vec3(1.0, 0.30, 0.06);

varying vec4 paint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	paint = COLOR;
}

void fragment() {
	float fine = texture(valley_noise, world_position.xz * 0.55).b;
	ALBEDO = mix(low, pale, smoothstep(0.45, 0.80, paint.r + (fine - 0.5) * 0.5)) * mix(0.88, 1.08, fine);
	EMISSION = glow * paint.b * 0.16 * (0.75 + 0.25 * sin(TIME * 2.1 + world_position.x));
	ROUGHNESS = 1.0;
}
