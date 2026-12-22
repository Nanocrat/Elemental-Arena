// Shared by the ink HUD shaders: the noise the brush is made of and pixel coverage.

uniform float stroke_seed = 0.0;
// From 0 to 1 the ink dries away, starting where the brush first landed.
uniform float dried = 0.0;

float hash(vec2 p) {
	// No sin(): its rounding differs between neighbouring cells and shows as steps.
	vec3 v = fract(vec3(p.xyx + stroke_seed * 17.0) * 0.1031);
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cover(float inside) {
	return clamp(inside + 0.5, 0.0, 1.0);
}

// How much is still there of what was painted at `p`, `along` (0 to 1) the stroke.
float undried(vec2 p, float along) {
	float grain = noise(vec2(p.x / 34.0, p.y / 5.0)) * 0.65 + noise(p / 4.0) * 0.35;
	return 1.0 - smoothstep(grain - 0.12, grain + 0.12, dried * 2.25 - along - 0.12);
}
