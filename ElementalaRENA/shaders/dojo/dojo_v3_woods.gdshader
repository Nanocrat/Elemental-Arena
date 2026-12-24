// The mountainside: one crowned canopy (vertex colour r = height within a tree top, g = autumn 0 .. evergreen 1,
// b = bare crag, a = that tree's own tone, 1 = turf round the compound), paling into the valley haze.
shader_type spatial;
render_mode fog_disabled;
#include "dojo_v3_light.gdshaderinc"

uniform sampler2D rock_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 haze : source_color = vec3(0.70, 0.76, 0.84);

uniform float forest_gain = 5.0;

varying vec4 crown;
varying vec3 world_normal;

void vertex() {
	crown = COLOR;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = world_position;
	float away = length(VERTEX);
	float tufts = texture(valley_noise, p.xz * 0.16 + p.y * 0.09).b;
	float drift = texture(valley_noise, p.xz * 0.014).g;
	vec3 red = vec3(0.42, 0.075, 0.03);
	vec3 gold = vec3(0.46, 0.20, 0.035);
	vec3 olive = vec3(0.13, 0.18, 0.04);
	vec3 pine = vec3(0.035, 0.105, 0.05);
	float hue = clamp(crown.g + (drift - 0.5) * 0.15, 0.0, 1.0);
	vec3 leaf = hue < 0.33 ? mix(red, gold, hue * 3.0) : hue < 0.62 ? mix(gold, olive, (hue - 0.33) * 3.45) : mix(olive, pine, (hue - 0.62) * 2.63);
	float turf = step(0.9, crown.a);
	float near = 1.0 - smoothstep(60.0, 190.0, away);
	leaf *= mix(0.13, 1.05, smoothstep(0.05, 0.95, crown.r + (tufts - 0.5) * 0.5 * near)) * (0.55 + crown.a);
	// Painted clumps of leaves over each crown, seen from above and from the side.
	float leaves_top = dot(texture(forest_texture, p.xz * 0.075).rgb, vec3(0.333));
	float leaves_side = dot(texture(forest_texture, vec2(p.x + p.z, p.y * 1.3) * 0.075).rgb, vec3(0.333));
	float clumps = mix(leaves_side, leaves_top, smoothstep(0.4, 0.8, world_normal.y));
	leaf *= mix(1.0, clamp(clumps * forest_gain, 0.35, 1.8), 1.0 - smoothstep(120.0, 260.0, away));
	vec3 rock = texture(rock_texture, vec2(p.x + p.z, p.y) * 0.05).rgb * vec3(0.92, 0.90, 0.92);
	vec3 colour = mix(leaf, rock, smoothstep(0.35, 0.65, crown.b + (tufts - 0.5) * 0.25));
	colour = mix(colour, texture(moss_texture, p.xz * 0.2).rgb * mix(0.7, 1.05, drift), turf);
	float air = 1.0 - exp(-max(away - 45.0, 0.0) * 0.0030);
	air = clamp(air + smoothstep(-4.0, -50.0, p.y) * 0.35, 0.0, 0.8);
	ALBEDO = colour * (1.0 - air);
	EMISSION = haze * air * 0.62;
	gloss = 0.0;
	sharpness = 40.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
