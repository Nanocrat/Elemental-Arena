// Small meadow flowers: painted vertex colours, swaying from the foot.
shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
#include "valley_light.gdshaderinc"
#include "burn.gdshaderinc"

varying vec3 tint;
varying vec3 up_normal;

void vertex() {
	vec3 at = VERTEX;
	at.xz += wind_at(MODEL_MATRIX[3].xyz, fract(MODEL_MATRIX[3].x)) * 0.35 * (VERTEX.y - MODEL_MATRIX[3].y);
	float fire = burnt(MODEL_MATRIX[3].xz).x;
	at.y = mix(at.y, MODEL_MATRIX[3].y, fire * 0.85);
	VERTEX = at;
	world_position = at;
	tint = mix(COLOR.rgb, vec3(0.05), fire);
	up_normal = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	NORMAL = up_normal;
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
