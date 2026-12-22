// Leaf cards (canopies, bushes, ivy, ferns): cut-out leaves shaded as one round mass, darker low and
// inside, sunlit on top, swaying with the valley's gusts. Vertex colour r = light, g/b = random.
shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
#include "valley_light.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 low_tint = vec3(0.46, 0.62, 0.66);
uniform vec3 top_tint = vec3(1.06, 1.02, 0.82);
uniform float sway = 0.16;
// Ivy hangs from its top edge and ferns stand on their foot: only the free end moves.
uniform bool hang = false;

varying vec3 soft_normal;
varying vec3 leaf;

void vertex() {
	vec3 root = VERTEX;
	leaf = COLOR.rgb;
	float free = hang ? UV.y : 1.0;
	vec2 push = wind_at(root, COLOR.g) * sway * free;
	vec3 offset = vec3(push.x, (sin(TIME * 3.1 + COLOR.b * 6.28) * 0.25 - 0.1) * sway * free, push.y);
	VERTEX += offset;
	world_position = root + offset;
	soft_normal = normalize((VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 colour = texture(leaf_texture, UV);
	ALPHA = colour.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	NORMAL = normalize(soft_normal);
	vec3 tint = mix(low_tint, top_tint, smoothstep(0.1, 0.95, leaf.r));
	tint *= mix(vec3(0.92, 0.98, 1.0), vec3(1.1, 1.02, 0.86), leaf.g);
	ALBEDO = colour.rgb * tint;
	ROUGHNESS = 1.0;
}
