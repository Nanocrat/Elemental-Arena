// The Ember Spire's smoke: one upright card turned to the camera, billowing upwards, lit red from the crater
// below, with lightning now and then. UV y = 1 at the mouth.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D valley_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 smoke_lit : source_color = vec3(0.40, 0.29, 0.32);
uniform vec3 smoke_dark : source_color = vec3(0.12, 0.10, 0.15);
uniform vec3 ember : source_color = vec3(0.90, 0.24, 0.07);
uniform float eruption = 0.0;

void vertex() {
	// Turn round the upright axis only.
	vec3 away = normalize(vec3(CAMERA_POSITION_WORLD.x - MODEL_MATRIX[3].x, 0.0, CAMERA_POSITION_WORLD.z - MODEL_MATRIX[3].z));
	mat4 turned = mat4(vec4(cross(vec3(0.0, 1.0, 0.0), away), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(away, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * turned;
}

void fragment() {
	float rise = 1.0 - UV.y;
	float big = texture(valley_noise, vec2(UV.x * 0.55, rise * 0.75 - TIME * 0.013)).g;
	float puff = texture(valley_noise, vec2(UV.x * 1.5 + 0.3, rise * 1.9 - TIME * 0.030)).g;
	float small = texture(valley_noise, vec2(UV.x * 3.1, rise * 4.0 - TIME * 0.055)).b;
	float lean = UV.x - 0.42 - 0.20 * rise * rise;
	float wide = 0.055 + 0.26 * pow(rise, 0.75);
	float inside = 1.0 - abs(lean) / wide + (big - 0.4) * 0.9 * smoothstep(0.0, 0.2, rise) + (puff - 0.4) * 0.8 * smoothstep(0.0, 0.15, rise) + (small - 0.5) * 0.25;
	float body = smoothstep(0.18, 0.30, inside);
	// Each billow has a lit side, in flat steps.
	float billow = smoothstep(0.38, 0.46, puff * 0.55 + big * 0.35 + small * 0.12 + lean * 0.5);
	vec3 colour = mix(smoke_dark, smoke_lit, billow);
	float fire = 1.0 - smoothstep(0.0, 0.42 + 0.25 * eruption, rise);
	colour = mix(colour, ember * mix(0.35, 1.0, billow) * (1.0 + 0.5 * eruption), fire * fire * 0.9);
	float beat = floor(TIME * 9.0);
	float strike = step(0.88, fract(sin(floor(TIME * 0.7) * 91.7) * 4375.5)) * step(0.45, fract(sin(beat * 12.9) * 43758.5));
	colour += vec3(0.45, 0.42, 0.90) * strike * smoothstep(0.35, 0.7, big);
	ALBEDO = colour;
	ALPHA = body * (1.0 - smoothstep(0.55, 0.95, rise)) * smoothstep(0.0, 0.03, rise) * smoothstep(0.0, 0.1, UV.x) * smoothstep(1.0, 0.9, UV.x);
}
