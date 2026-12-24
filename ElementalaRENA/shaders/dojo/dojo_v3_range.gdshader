// Far ranges in washes, like an ink painting: each paler and bluer than the one in front, dissolving at the foot
// into mist lit by the sun. Vertex colour r = distance, g = height up the slope, b = spur.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 near_colour : source_color = vec3(0.27, 0.40, 0.40);
uniform vec3 far_colour : source_color = vec3(0.60, 0.68, 0.82);
uniform vec3 mist : source_color = vec3(0.98, 0.90, 0.80);
uniform vec3 sun_direction = vec3(0.45, 0.77, 0.46);

varying vec3 world_normal;
varying vec3 at;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float around = atan(at.x, at.z - 40.0);
	float wash = texture(valley_noise, vec2(around * length(at.xz) * 0.0045, at.y * 0.0060 + COLOR.r)).g;
	float facing = smoothstep(-0.15, 0.65, dot(normalize(world_normal), sun_direction) * mix(0.45, 1.0, COLOR.r) + (wash - 0.5) * 1.3 + (COLOR.b - 0.5) * 0.25);
	vec3 colour = mix(near_colour, far_colour, pow(COLOR.r, 0.72));
	colour *= mix(0.86, 1.0, COLOR.r) * mix(vec3(0.80, 0.84, 0.95), vec3(1.16, 1.06, 0.94), facing * mix(1.0, 0.55, COLOR.r));
	float snow = step(0.95, COLOR.r) * smoothstep(0.70, 0.80, COLOR.g + (wash - 0.5) * 0.35);
	colour = mix(colour, vec3(0.97, 0.96, 0.97) * mix(0.84, 1.0, facing), snow);
	float foot = 1.0 - smoothstep(0.22, 0.95, COLOR.g + (wash - 0.5) * 0.25);
	ALBEDO = mix(colour, mist, foot * mix(0.72, 0.95, COLOR.r));
}
