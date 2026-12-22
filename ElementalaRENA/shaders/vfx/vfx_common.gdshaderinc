// Shared parts of the VFX shaders (VFX revamp part 1). Texture channels: see
// tools/generate_vfx_textures.py (sheets: R = ramp value, G = dissolve order, A = coverage).

// 0 = none, 1 = face the camera, 2 = turn around the local Y axis (velocity-aligned streaks).
uniform int billboard_mode : hint_range(0, 2) = 0;
// Soft intersection with the scene (metres over which the effect fades into geometry).
uniform float soft_distance = 0.35;
uniform sampler2D vfx_depth_tex : hint_depth_texture, filter_nearest;

// Per-instance controls written by VfxPlayer (set_instance_shader_parameter).
instance uniform float instance_erosion = 0.0;
instance uniform float intensity = 1.0;
instance uniform float age = 0.0;
// 0..1, different for every play (which frame a loop starts on, mirrored or not).
instance uniform float seed = 0.0;
// Turn of a camera-facing card (radians).
instance uniform float roll = 0.0;

void vfx_billboard(inout mat4 modelview, mat4 model, mat4 view, mat4 inv_view) {
	if (billboard_mode == 0) {
		return;
	}
	vec3 scale = vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
	if (billboard_mode == 1) {
		mat4 m = mat4(inv_view[0] * scale.x, inv_view[1] * scale.y, inv_view[2] * scale.z, model[3]);
		modelview = view * m;
	} else {
		vec3 axis = normalize(model[1].xyz);
		vec3 to_cam = normalize(inv_view[3].xyz - model[3].xyz);
		vec3 side = normalize(cross(axis, to_cam));
		vec3 fwd = cross(side, axis);
		mat4 m = mat4(vec4(side * scale.x, 0.0), vec4(axis * scale.y, 0.0), vec4(fwd * scale.z, 0.0), model[3]);
		modelview = view * m;
	}
}

float vfx_soft_fade(vec2 screen_uv, vec3 vertex, mat4 inv_projection) {
	if (soft_distance <= 0.0) {
		return 1.0;
	}
	float depth = texture(vfx_depth_tex, screen_uv).r;
	vec4 scene = inv_projection * vec4(screen_uv * 2.0 - 1.0, depth, 1.0);
	scene.xyz /= scene.w;
	// View space looks down -Z: distance from the camera is -z.
	return clamp((-scene.z - -vertex.z) / soft_distance, 0.0, 1.0);
}

// The dissolve band: 1 where `order` survives the erosion threshold `e`, with a soft edge.
float vfx_erode(float order, float e, float edge_soft) {
	return smoothstep(e - edge_soft, e + edge_soft, order + (e <= 0.0 ? 1.0 : 0.0));
}
