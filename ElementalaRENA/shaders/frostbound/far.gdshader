// Snow mountains behind the town, sinking into dusk haze (vertex colour r = distance, g = height).
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 rock_near : source_color = vec3(0.17, 0.20, 0.30);
uniform vec3 rock_far : source_color = vec3(0.30, 0.32, 0.44);
uniform vec3 snow_shade : source_color = vec3(0.32, 0.36, 0.50);
uniform vec3 snow_lit : source_color = vec3(0.56, 0.49, 0.54);
uniform vec3 haze : source_color = vec3(0.46, 0.45, 0.55);
uniform vec3 sun_direction = vec3(0.546, 0.616, 0.567);

varying vec3 world_normal;
varying vec3 at;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float lit = smoothstep(0.35, 0.55, dot(normalize(world_normal), sun_direction));
	float speck = texture(valley_noise, vec2(atan(at.x, at.z) * 2.2, at.y * 0.012)).g;
	vec3 colour = mix(rock_near, rock_far, COLOR.r);
	float snow = smoothstep(0.28, 0.42, COLOR.g + (speck - 0.5) * 0.5);
	colour = mix(colour, mix(snow_shade, snow_lit, lit), snow);
	ALBEDO = mix(colour, haze, max(1.0 - smoothstep(0.02, 0.6, COLOR.g), 0.0) * mix(0.55, 0.85, COLOR.r) + COLOR.r * 0.15);
}
